import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/ai/goalvdline_autonomous_simulator.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/screens/scorers_screen.dart';
import 'package:smartbet_ai_new/services/goalvdline_daily_simulator_memory.dart';
import 'package:smartbet_ai_new/services/personal_coupon_review_service.dart';
import 'package:smartbet_ai_new/services/personal_coupon_store.dart';
import 'package:smartbet_ai_new/services/scorer_candidate_service.dart';
import 'package:smartbet_ai_new/widgets/add_to_personal_coupon_button.dart';
import 'package:smartbet_ai_new/widgets/player_shots_panel.dart';

final now = DateTime.now().toUtc();
final kickoff = now.add(const Duration(days: 3));

MatchModel fixture({String status = 'NS', int? season = 2025, int away = 2,
    DateTime? time}) => MatchModel.fromApi({
  'fixture': {'id': 42, 'date': (time ?? kickoff).toIso8601String(), 'status': {'short': status}},
  'league': {'id': 10, 'name': 'Serie A', 'country': 'Italy', 'season': season},
  'teams': {'home': {'id': 1, 'name': 'Casa'}, 'away': {'id': away, 'name': 'Ospite'}},
});

Map<String, dynamic> player(int id, {Object? on = 8, int total = 16,
    int team = 1, int season = 2025, int minutes = 720, int starts = 8,
    String role = 'Defender'}) => {
  'player': {'id': id, 'name': 'Test $id'},
  'statistics': [
    {
      'team': {'id': team}, 'league': {'id': 10, 'season': season},
      'games': {'appearences': 10, 'minutes': minutes, 'lineups': starts, 'position': role},
      'goals': {'total': 0},
      'shots': {'on': on, 'total': total},
    }
  ],
};

ScorerCandidateService service(List<dynamic> players, {List<Uri>? requests,
    int xi = 0, bool fail = false, List<int> out = const [], bool paginate = false}) {
  final api = ScorerCandidateService(client: MockClient((req) async {
    requests?.add(req.url);
    final path = req.url.path;
    final page = int.parse(req.url.queryParameters['page'] ?? '1');
    final home = req.url.queryParameters['team'] == '1';
    final rows = switch (path) {
      '/football/api/players' => home && (!paginate || page == 2)
          ? players : home ? [player(100, on: null)] : [],
      '/football/api/fixtures/lineups' => [
        if (xi > 0) {
          'team': {'id': 1},
          'startXI': [for (var i = 1; i <= xi; i++) {'player': {'id': i}}],
          'substitutes': [{'player': {'id': 12}}],
        },
      ],
      '/football/api/injuries' => [for (final id in out) {'player': {'id': id}}],
      _ => throw StateError(path),
    };
    return http.Response(jsonEncode({
      'response': rows,
      'errors': [if (fail) 'Quota exceeded'],
      'paging': {'current': page, 'total': paginate && home ? 2 : 1},
    }), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  }));
  addTearDown(api.dispose);
  return api;
}

DailySimulatorMemoryRecord forecast({bool scoreOnly = false, bool quarantine = false}) =>
    DailySimulatorMemoryRecord(DailySimulatorForecast(
      fixtureId: 42, leagueId: 10, homeId: 1, awayId: 2, simulations: 20000,
      homeMatches: 10, awayMatches: 10, competitionMatches: 30,
      country: 'Italy', league: 'Serie A', homeTeam: 'Casa', awayTeam: 'Ospite',
      modelVersion: scoreOnly ? GoalVdLineAutonomousSimulator.scoreModelVersion
          : GoalVdLineAutonomousSimulator.modelVersion,
      parameterVersion: GoalVdLineAutonomousSimulator.parameterVersion,
      kickoff: kickoff, asOf: now, recordedAt: now,
      probabilities: {for (final key in ['1','X','2','1X','X2','12','GOAL','NO GOAL',
        'OVER 1.5','UNDER 1.5','OVER 2.5','UNDER 2.5']) key: 1/3},
      exactScores: {'3-1': 1}, halftimeScores: {'1-0': 1}, meanHomeGoals: 3, meanAwayGoals: 1,
    ), quarantined: quarantine);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('non-scorers qualify on shots and only matching, measured stats count', () async {
    final requests = <Uri>[];
    final mixed = player(1);
    mixed['statistics'] = <dynamic>[
      ...mixed['statistics'],
      ...player(1, team: 3)['statistics'],
      ...player(1, season: 2024)['statistics'],
      ...player(1, on: null)['statistics'],
    ];
    final api = service([
      mixed, player(2, on: null, role: 'Attacker'), player(3, on: 17),
      player(4, minutes: 269), player(5, on: 'NaN'), player(6, on: -1),
      player(7, starts: 3), player(8, role: 'Goalkeeper'), player(9, on: 0),
      player(10, season: 2024), player(11, team: 3), player(12, starts: 11),
      player(13), player(13, on: 12),
    ], requests: requests, paginate: true);
    final p = (await api.shotsForMatch(fixture())).single;
    expect(p.id, 1);
    expect(p.confirmed, isFalse);
    expect(p.minutes, 720);
    expect(p.onTarget, 8);
    expect(p.probability(true), lessThan(p.probability(false)));
    expect(requests, hasLength(5));
    expect(requests.where((u) => u.path.endsWith('/players'))
        .every((u) => u.queryParameters['season'] == '2025'), isTrue);
    expect(requests.any((u) => u.path.contains('odds')), isFalse);
  });

  test('injured players, substitutes and players outside the XI are excluded', () async {
    final api = service([player(1), player(2), player(12), player(13)], xi: 11, out: [2]);
    final pick = (await api.shotsForMatch(fixture())).single;
    expect(pick.id, 1);
    expect(pick.confirmed, isTrue);
    expect(pick.market(false), contains('Over 0.5'));
    expect(pick.market(true), contains('Over 1.5'));
  });

  test('invalid feeds are not treated as an absent official lineup', () async {
    for (final api in [service([player(1)], xi: 3), service([player(1)], fail: true)]) {
      await expectLater(api.shotsForMatch(fixture()), throwsA(anything));
    }
  });

  test('no requests for missing season, postponed or started fixtures', () async {
    final requests = <Uri>[];
    final api = service([player(1)], requests: requests);
    for (final m in [fixture(status: 'PST'), fixture(status: '1H'), fixture(season: null),
      fixture(time: now), fixture(away: 1)]) {
      expect(await api.shotsForMatch(m), isEmpty);
    }
    expect(requests, isEmpty);
  });

  test('optional context is matched, bounded and cannot fill missing data', () async {
    final api = service([player(1)]);
    final m = fixture();
    final base = (await api.shotsForMatch(m)).single;
    final adjusted = (await api.shotsForMatch(m, record: forecast())).single;
    expect(adjusted.estimate.lambda, closeTo(base.estimate.lambda * 1.1, 1e-10));
    expect(PlayerShots.contextFor(fixture(away: 3), forecast(), now), isNull);
    expect(PlayerShots.contextFor(m, forecast(quarantine: true), now), isNull);
    expect(PlayerShots.contextFor(m, forecast(scoreOnly: true), now), isNull);
    expect(await service([player(2, on: null)]).shotsForMatch(m, record: forecast()), isEmpty);
  });

  testWidgets('switching market does not trigger a scan', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ScorersScreen()));
    await tester.tap(find.text('TIRI IN PORTA'));
    await tester.pumpAndSettle();
    expect(find.text('Cerca tiratori'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('pali e traverse'), findsOneWidget);
    await tester.tap(find.text('POSSIBILI MARCATORI'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerShotsPanel), findsNothing);
  });

  testWidgets('one fixture, selectable lines, confirmed combo and manual settlement', (tester) async {
    final api = service([player(1), player(2)], xi: 11);
    await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: Scaffold(
      body: SingleChildScrollView(child: PlayerShotsPanel(
        service: api, loadMatches: () async => [fixture()],
      )),
    )));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    await tap(find.text('Scegli una partita'));
    await tap(find.text('Casa – Ospite'));
    expect(find.text('Titolare confermato'), findsNWidgets(2));
    await tap(find.text('Over 1,5').first);
    final first = tester.widget<AddToPersonalCouponButton>(find.byType(AddToPersonalCouponButton).first);
    expect(first.market, endsWith('Over 1.5'));
    expect(first.odds, isNull);
    expect(first.experimental, isTrue);
    await tap(find.byType(CheckboxListTile).first);
    await tap(find.byType(CheckboxListTile).last);
    final button = tester.widget<AddToPersonalCouponButton>(find.byType(AddToPersonalCouponButton).last);
    expect(button.market, startsWith('Combo tiri in porta'));
    expect(button.probability, isNull);
    expect(button.odds, isNull);
    final store = PersonalCouponStore.instance;
    await store.create('Test B95');
    final id = store.coupons.last.id;
    for (final item in [first, button]) {
      final pick = PersonalSelection(
        fixtureId: item.fixtureId, match: item.match, market: item.market,
        source: item.source, kickoffAt: item.kickoffAt, capturedAt: now,
        probability: item.probability,
      );
      expect(await store.addSelection(id, pick), isTrue);
      expect(await store.addSelection(id, pick), isFalse);
      final verified = pick.withVerifiedScore(PersonalVerifiedScore(
        homeGoals: 5, awayGoals: 0, verifiedAt: kickoff.add(const Duration(hours: 3)),
      ));
      expect(const PersonalCouponReviewService().review(verified, []).status,
          PersonalPickReviewStatus.unsupported);
    }
    expect(store.coupons.last.byFixture['42'], hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
