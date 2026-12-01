import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_goal_catalog.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_markets_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_result_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_observation_store.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_market_settlement.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const catalog = GoalVdLineExtraGoalCatalog.multigol;
  const combos = GoalVdLineExtraGoalCatalog.comboTempi;
  const specials = GoalVdLineExtraGoalCatalog.specialGoals;
  const settlement = GoalVdLineExtraMarketResultService();
  final kickoff = DateTime.utc(2026, 12, 1, 20);
  GoalVdLineExtraObservation record(String market, double p, {
    DateTime? recordedAt, int fixture = 42,
  }) => GoalVdLineExtraObservation(
    fixtureId: fixture, leagueId: 135, league: 'Serie A', country: 'Italia',
    market: market, probability: p, kickoff: kickoff,
    recordedAt: recordedAt ?? kickoff.subtract(const Duration(hours: 1)),
  );

  test('B82 catalogues are distinct and excluded from FT-only settlement', () {
    final names = [...catalog, ...combos, ...specials];
    expect(names.length, 121);
    expect(names.toSet().length, names.length);
    for (final m in names) {
      expect(GoalVdLineExtraMarketsService.isExtraMarket(m), isTrue);
      expect(SmartBetAnalysisMarketSettlement.evaluate(
        market: m, homeGoals: 2, awayGoals: 1),
        SmartBetAnalysisSettlement.unsupported, reason: m);
    }
    expect(GoalVdLineExtraMarketsService.visibleFamilies,
        isNot(contains(GoalVdLineExtraMarketFamily.totalCorners)));
    expect(GoalVdLineExtraMarketsService.visibleFamilies,
        isNot(contains(GoalVdLineExtraMarketFamily.totalShotsOnTarget)));
  });

  test('B82 joint HT/FT respects impossible scores and outcome partitions', () {
    final p = GoalVdLineExtraGoalCatalog.scenarios(
        home: 1.8, away: 0.9, markets: combos);
    expect(combos.every((m) =>
        p[m] != null && p[m]! >= 0 && p[m]! <= 100), isTrue);
    final exact = combos.take(9).fold<double>(0, (a, m) => a + p[m]!);
    expect(exact, closeTo(100, 1e-7));
    expect(p['HTFT 1/X U1.5'], closeTo(0, 1e-10));
    expect(p['HTFT 1/2 U2.5'], closeTo(0, 1e-10));
    expect(p['HTFT X/1 O1.5']! + p['HTFT X/1 U1.5']!,
        closeTo(p['HTFT X/1']!, 1e-8));
    expect(p['HTFT 1X/1X']!,
        closeTo(p['HTFT 1/1']! + p['HTFT 1/X']! +
            p['HTFT X/1']! + p['HTFT X/X']!, 1e-8));
  });

  test('B82 multigol intervals, clean sheet and N/D without event data', () {
    final p = GoalVdLineExtraGoalCatalog.scenarios(
        home: 1.8, away: 0.9, markets: [...catalog, ...specials]);
    expect(p['MULTIGOL 1T 1-4']!,
        greaterThan(p['MULTIGOL 1T 1-2']!));
    expect(p['RETE INVIOLATA CASA SI']! + p['RETE INVIOLATA CASA NO']!,
        closeTo(100, 1e-8));
    expect(p['PRIMO GOL 1T CASA'], isNull);
    expect(p['MINUTO PRIMO GOL CASA 16-30'], isNull);
    expect(GoalVdLineExtraGoalCatalog.scenarios(home: double.nan,
      away: 1, markets: combos).values.every((v) => v == null), isTrue);
  });

  test('B82 verified period settlement, no guess of first-goal timing', () {
    const score = GoalVdLineVerifiedExtraOutcome(
      homeAtHalfTime: 0, awayAtHalfTime: 1,
      homeAtFullTime: 3, awayAtFullTime: 1,
    );
    expect(settlement.evaluate(market: 'HTFT 2/1', verified: score),
        GoalVdLineExtraSettlement.correct);
    expect(settlement.evaluate(market: 'HTFT 2/1 U2.5', verified: score),
        GoalVdLineExtraSettlement.wrong);
    expect(settlement.evaluate(market: 'MULTIGOL 2T 2-3', verified: score),
        GoalVdLineExtraSettlement.correct);
    expect(settlement.evaluate(market: 'RETE INVIOLATA CASA SI', verified: score),
        GoalVdLineExtraSettlement.wrong);
    expect(settlement.evaluate(market: 'PRIMO GOL FT OSPITE', verified: score),
        GoalVdLineExtraSettlement.unsupported);
    expect(settlement.evaluate(market: 'HTFT 2/1', verified:
      const GoalVdLineVerifiedExtraOutcome(homeAtFullTime: 3, awayAtFullTime: 1)),
        GoalVdLineExtraSettlement.unsupported);
  });

  test('B82 archive deduplicates, excludes late forecasts and verifies exact kickoff',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = GoalVdLineExtraObservationStore();
    final count = await store.append([
      record('1T X', 0.6),
      record('1T X', 0.7),
      record('HTFT X/1', 0.4),
      record('PRIMO GOL FT CASA', 0.5),
      record('2T 2', 0.4, recordedAt: kickoff),
    ]);
    expect(count, 3);
    final after = kickoff.add(const Duration(hours: 5));
    Map<String, Object> fixture(DateTime date) => {
      'fixture': {'id': 42, 'date': date.toIso8601String(),
        'status': {'short': 'FT'}},
      'score': {'halftime': {'home': 0, 'away': 0},
        'fulltime': {'home': 2, 'away': 1}},
    };
    expect(await store.resolvePending(now: after,
        fetchByDate: (_) async => [fixture(kickoff.add(const Duration(days: 1)))]),
        0);
    expect(await store.resolvePending(now: after,
        fetchByDate: (_) async => [fixture(kickoff)]), 2);
    final stored = await store.read();
    expect(stored.length, 3);
    expect(stored.first.probability, 0.6);
    expect(stored.first.correct, isTrue);
    expect(stored.first.verified?.homeAtHalfTime, 0);
    expect(stored.last.correct, isNull);
    final evidence = GoalVdLineExtraEvidence.fromRecords(stored);
    expect(evidence.resolved, 2);
    expect(evidence.fixtures, 1);
    expect(evidence.correct, 2);
    expect(evidence.brier, closeTo((0.16 + 0.36) / 2, 1e-10));
    expect(evidence.enoughForResearch, isFalse);
  });

  test('B82: bounded refresh rotates through older pending dates after restart', () async {
    SharedPreferences.setMockInitialValues({});
    final store = GoalVdLineExtraObservationStore();
    await store.append([
      for (var i = 0; i < 10; i++)
        GoalVdLineExtraObservation(
          fixtureId: i + 1, leagueId: 135, league: 'Serie A', country: 'Italia',
          market: '1T X', probability: 0.5,
          kickoff: kickoff.subtract(Duration(days: i)),
          recordedAt: kickoff.subtract(Duration(days: i, hours: 2)),
        ),
    ]);
    final requested = <DateTime>[];
    Future<List<dynamic>> fetch(DateTime day) async {
      requested.add(day);
      return [];
    }
    final now = kickoff.add(const Duration(hours: 8));
    await store.resolvePending(now: now, fetchByDate: fetch);
    expect(requested.length, 7);
    await GoalVdLineExtraObservationStore().resolvePending(
        now: now, fetchByDate: fetch);
    expect(requested.length, 14);
    expect(requested.toSet().length, 10);
    expect((await store.read()).length, 10);
  });

  test('B82: overlapping archive refreshes share requests', () async {
    SharedPreferences.setMockInitialValues({});
    final store = GoalVdLineExtraObservationStore();
    await store.append([record('1T X', 0.5)]);
    var calls = 0;
    Future<List<dynamic>> fetch(DateTime day) async {
      calls++;
      return [];
    }
    final now = kickoff.add(const Duration(hours: 8));
    await Future.wait([
      store.resolvePending(now: now, fetchByDate: fetch),
      store.resolvePending(now: now, fetchByDate: fetch),
    ]);
    expect(calls, 1);
  });
}
