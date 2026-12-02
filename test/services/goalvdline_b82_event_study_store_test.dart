import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_event_study_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_event_forecast_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_goal_catalog.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_result_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_observation_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_verified_goal_timeline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime.utc(2026, 8, 1, 15);
  final now = start.add(const Duration(days: 120));
  DateTime kickoff(int id) => start.add(Duration(days: (id - 1) ~/ 5));
  GoalVdLineExtraObservation record(int id, {int league = 135}) =>
      GoalVdLineExtraObservation(
        fixtureId: id, leagueId: league, league: 'Serie A', country: 'Italia',
        market: '1T 1', probability: 0.6,
        kickoff: kickoff(id),
        recordedAt: kickoff(id).subtract(const Duration(hours: 1)),
        resolvedAt: kickoff(id).add(const Duration(hours: 5)),
        correct: true,
        verified: const GoalVdLineVerifiedExtraOutcome(
          homeAtHalfTime: 1, awayAtHalfTime: 0,
          homeAtFullTime: 1, awayAtFullTime: 1,
        ),
      );
  Map<String, dynamic> detail(int id, {int league = 135}) => {
    'fixture': {'id': id, 'date': kickoff(id).toIso8601String(),
      'status': {'short': 'FT'}},
    'league': {'id': league},
    'teams': {'home': {'id': 10}, 'away': {'id': 20}},
    'score': {
      'halftime': {'home': 1, 'away': 0},
      'fulltime': {'home': 1, 'away': 1},
    },
    'events': [
      {'type': 'Goal', 'detail': 'Normal Goal',
        'team': {'id': 10}, 'time': {'elapsed': 20}},
      {'type': 'Goal', 'detail': 'Normal Goal',
        'team': {'id': 20}, 'time': {'elapsed': 70}},
    ],
  };

  test('B82 one request per collection, 20 distinct IDs and persistent rotation', () async {
    SharedPreferences.setMockInitialValues({});
    final store = GoalVdLineEventStudyStore();
    final records = [for (var i = 1; i <= 25; i++) record(i)];
    var calls = 0;
    final seen = <int>{};
    Future<List<dynamic>> fetch(List<int> ids) async {
      calls++;
      expect(ids.length, lessThanOrEqualTo(20));
      seen.addAll(ids);
      return ids.map(detail).toList();
    }
    final first = await store.collect([...records, ...records],
        fetchDetails: fetch, now: now);
    expect(first.attempted, 20);
    expect(first.added, 20);
    final second = await GoalVdLineEventStudyStore().collect(records,
        fetchDetails: fetch, now: now);
    expect(second.added, 5);
    expect(seen.length, 25);
    expect(calls, 2);
    expect((await store.read()).length, 25);
    final third = await store.collect(records, fetchDetails: fetch, now: now);
    expect(third.attempted, 0);
    expect(calls, 2);
  });

  test('B82 mismatched league, duplicate or incomplete events never enter study', () async {
    SharedPreferences.setMockInitialValues({});
    final store = GoalVdLineEventStudyStore();
    final records = [record(1), record(2), record(3), record(4)];
    final report = await store.collect(records, now: now, fetchDetails: (_) async => [
      detail(1), detail(2, league: 999),
      detail(3), detail(3),
      detail(4)..['events'] = [],
    ]);
    expect(report.added, 1);
    expect(report.unavailable, 3);
    expect((await store.read()).single.timeline.fixtureId, 1);
  });

  test('B84 historical league bootstrap is bounded and verifies scores and identity', () async {
    SharedPreferences.setMockInitialValues({});
    final store = GoalVdLineEventStudyStore();
    Map<String, dynamic> named(int id) => detail(id)..['league'] = {
      'id': 135, 'name': 'Serie A', 'country': 'Italy',
    };
    var seasonCalls = 0, detailCalls = 0;
    final report = await store.collectLeagueHistory(leagueId: 135, season: 2026,
      now: now,
      fetchSeason: () async { seasonCalls++; return [for (var i = 1; i <= 25; i++) named(i)]; },
      fetchDetails: (ids) async { detailCalls++;
        expect(ids, hasLength(20));
        return [for (final id in ids) named(id)];
      });
    expect(report.added, 20);
    expect(seasonCalls, 1);
    expect(detailCalls, 1);
    expect(await store.read(), hasLength(20));
  });

  test('B84 forecasts normalize each goal timing category and reject thin samples', () {
    final samples = [
      for (var i = 1; i <= 100; i++)
        GoalVdLineEventSample(
          leagueId: 135, league: 'Serie A', country: 'Italia',
          verifiedAt: kickoff(i).add(const Duration(hours: 5)),
          timeline: GoalVdLineVerifiedGoalTimeline.fromFixture(detail(i),
              expectedFixtureId: i, expectedKickoff: kickoff(i))!,
        ),
    ];
    const service = GoalVdLineEventForecastService();
    final markets = GoalVdLineExtraGoalCatalog.specialGoals
        .where(GoalVdLineVerifiedGoalTimeline.requiresTimeline).toList();
    final values = service.estimate(samples: samples, leagueId: 135,
      fixtureId: 1000, homeId: 10, awayId: 20, asOf: now, markets: markets);
    for (final prefix in ['PRIMO GOL FT ', 'PRIMO GOL 1T ', 'PRIMO GOL 2T ',
        'MINUTO PRIMO GOL PARTITA ', 'MINUTO PRIMO GOL CASA ',
        'MINUTO PRIMO GOL OSPITE ']) {
      final sum = values.where((e) => e.market.startsWith(prefix))
          .fold<double>(0, (a,e) => a + e.probabilityPercent!);
      expect(sum, closeTo(100, 1e-8));
    }
    final thin = service.estimate(samples: [...samples.take(99), samples.first],
      leagueId: 135, fixtureId: 1000, homeId: 10, awayId: 20,
      asOf: now, markets: markets);
    expect(thin.every((e) => e.probabilityPercent == null), isTrue);
    final targetExcluded = service.estimate(samples: samples,
      leagueId: 135, fixtureId: 1, homeId: 10, awayId: 20,
      asOf: now, markets: markets);
    expect(targetExcluded.every((e) => e.probabilityPercent == null), isTrue);
  });

  test('B84 event observation cannot settle without matching verified chronology', () {
    final k = kickoff(1);
    final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(detail(1),
        expectedFixtureId: 1, expectedKickoff: k)!;
    final observation = GoalVdLineExtraObservation(
      fixtureId: 1, leagueId: 135, homeTeamId: 10, awayTeamId: 20,
      league: 'Serie A', country: 'Italia', market: 'MINUTO PRIMO GOL PARTITA 16-30',
      probability: 0.6, kickoff: k, recordedAt: k.subtract(const Duration(hours: 1)),
      version: GoalVdLineExtraObservation.eventVersion);
    final score = record(1).verified!;
    expect(observation.valid, isTrue);
    expect(observation.resolve(true, now, score).valid, isFalse);
    expect(observation.resolve(false, now, score, timeline: timeline).valid, isFalse);
    final resolved = observation.resolve(true, now, score, timeline: timeline);
    expect(resolved.valid, isTrue);
    expect(GoalVdLineExtraObservation.fromJson(resolved.toJson())?.correct, isTrue);
  });

  test('B82 event rates require 100 distinct prior fixtures and 14 days in same league', () {
    final samples = [
      for (var i = 1; i <= 100; i++)
        GoalVdLineEventSample(
          leagueId: 135, league: 'Serie A', country: 'Italia',
          verifiedAt: kickoff(i).add(const Duration(hours: 5)),
          timeline: GoalVdLineVerifiedGoalTimeline.fromFixture(detail(i),
              expectedFixtureId: i, expectedKickoff: kickoff(i))!,
        ),
    ];
    GoalVdLineEventStudyReport check(Iterable<GoalVdLineEventSample> rows,
        {int league = 135, DateTime? cutoff}) =>
      GoalVdLineEventStudyStore.evaluate(rows, leagueId: league,
        market: 'PRIMO GOL FT CASA', asOf: cutoff ?? now);
    expect(check(samples.take(99)).frequency, isNull);
    expect(check(samples, league: 140).frequency, isNull);
    expect(check([...samples.take(20), ...samples.take(20)]).fixtures, 20);
    expect(check(samples, cutoff: start).frequency, isNull);
    final report = check(samples);
    expect(report.fixtures, 100);
    expect(report.days, 20);
    expect(report.frequency, 1);
  });
}
