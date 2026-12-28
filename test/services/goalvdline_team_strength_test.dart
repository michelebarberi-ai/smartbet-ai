import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/ai/goalvdline_continuous_strength.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_registration_service.dart';
import 'package:smartbet_ai_new/services/smartbet_simulation_shadow_capture_service.dart';
import 'package:smartbet_ai_new/services/smartbet_simulation_shadow_store.dart';
import 'package:smartbet_ai_new/services/team_form_service.dart';

Map<String, dynamic> game(
  int id,
  int day,
  int a,
  int b, {
  String status = 'FT',
  int home = 10,
  int away = 11,
  (int, int)? ninety,
}) => {
  'fixture': {
    'id': id,
    'date': DateTime.utc(2020, 1, day).toIso8601String(),
    'status': {'short': status},
  },
  'league': {'id': 20},
  'teams': {
    'home': {'id': home, 'name': 'A'},
    'away': {'id': away, 'name': 'B'},
  },
  'goals': {'home': a, 'away': b},
  if (ninety != null)
    'score': {
      'fulltime': {'home': ninety.$1, 'away': ninety.$2},
    },
};

TeamFormData form(int id, {int gf = 14, int ga = 10, int w = 5, int d = 2}) =>
    TeamFormData(
      teamId: id,
      teamName: 'T$id',
      matchesPlayed: 10,
      wins: w,
      draws: d,
      losses: 10 - w - d,
      goalsFor: gf,
      goalsAgainst: ga,
      homeWins: w,
      homeDraws: d,
      homeLosses: 10 - w - d,
      awayWins: 0,
      awayDraws: 0,
      awayLosses: 0,
      recentResults: const [],
    );

TeamFormService provider(
  List<Map<String, dynamic>> games,
  void Function() call,
) {
  final service = TeamFormService(
    client: MockClient((_) async {
      call();
      return http.Response(jsonEncode({'errors': {}, 'response': games}), 200);
    }),
  );
  addTearDown(service.dispose);
  return service;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TeamFormService.clearCache();
  });
  test(
    'Only confirmed regulation scores; no live, conflict, duplicate, target, or later game',
    () async {
      var calls = 0;
      final service = provider([
        game(1, 1, 2, 0),
        game(1, 1, 2, 0),
        game(2, 2, 0, 2, status: '2H'),
        game(3, 3, 1, 0, status: 'PST'),
        game(4, 4, 0, 1, status: 'PEN', ninety: (0, 0)),
        game(5, 5, 3, 2, status: 'AET', ninety: (2, 2)),
        game(6, 6, 3, 2, status: 'AET'),
        game(7, 7, 5, 0, ninety: (1, 0)),
        game(8, 8, 1, 0),
        game(8, 8, 0, 1),
        game(9, 9, 0, 1),
        game(10, 10, 0, 3),
        game(11, 11, 0, 4),
        game(12, 1, 1, -1),
        game(13, 1, 0, 0)..['goals'] = {'home': '?', 'away': 0},
        game(14, 2, 1, 2, home: 11, away: 10),
        game(15, 1, 2, 0, home: 17),
      ], () => calls++);
      final values = await Future.wait([
        service.getTeamForm(
          teamId: 10,
          fixtureId: 9,
          before: DateTime.utc(2020, 1, 10),
        ),
        service.getTeamForm(
          teamId: 10,
          fixtureId: 11,
          before: DateTime.utc(2020, 1, 11),
        ),
      ]);
      expect(calls, 1);
      final a = values.first!;
      expect(a.matchesPlayed, 4);
      expect(a.goalsFor, 6);
      expect(a.goalsAgainst, 3);
      expect(a.awayWins, 1);
      expect(a.recentResults, ['D', 'D', 'W', 'W']);
      expect(values.last!.losses, 2);
      expect(
        await service.getTeamForm(teamId: 10, before: DateTime.utc(2019)),
        isNull,
      );
      expect(calls, 1);
      expect(
        TeamFormService.cachedAt(
          teamId: 10,
          fixtureId: 42,
          kickoff: DateTime.utc(2021),
          asOf: DateTime.utc(2020),
        ),
        isNull,
      );
    },
  );
  test('Continuous ratings move with goals inside a single strength range', () {
    GoalVdLineContinuousStrength estimate(int gf) =>
        GoalVdLineContinuousStrength.estimate(form(10, gf: gf), form(11))!;
    for (var i = 8; i < 17; i++) {
      expect(estimate(i).signs.first, lessThan(estimate(i + 1).signs.first));
      expect(estimate(i).signs.reduce((x, y) => x + y), closeTo(1, 1e-10));
    }
    expect(GoalVdLineContinuousStrength.estimate(form(10), form(10)), isNull);
    expect(
      GoalVdLineContinuousStrength.estimate(
        form(10, w: 4, d: 3),
        form(11),
      )!.signs[1],
      greaterThan(estimate(14).signs[1]),
    );
    expect(
      GoalVdLineContinuousStrength.fromJson(estimate(9).toJson()).signs,
      estimate(9).signs,
    );
    expect(
      () => GoalVdLineContinuousStrength.fromJson({
        'homeN': 10,
        'awayN': 9,
        'p': [.6, .6, .1],
      }),
      throwsFormatException,
    );
  });
  test(
    'The first prospective strength is captured from both cached teams without another request',
    () async {
      final until = DateTime.now().toUtc().add(const Duration(days: 2));
      final match = MatchModel(
        fixtureId: 8941,
        homeTeamId: 10,
        awayTeamId: 11,
        homeTeam: 'A',
        awayTeam: 'B',
        league: 'L',
        leagueId: 20,
        country: 'Italy',
        countryCode: 'IT',
        date: until.toIso8601String(),
        leagueType: 'domestic',
        isEuropeanCup: false,
        isFriendly: false,
        isNational: false,
        aiWeight: .8,
        smartScore: 0,
        homeWin: 0,
        draw: 0,
        awayWin: 0,
        valueBet: '',
        odd: 0,
      );
      var calls = 0;
      final service = provider([
        game(21, 1, 1, 0),
        game(22, 2, 0, 0),
        game(23, 3, 2, 2),
      ], () => calls++);
      await service.getTeamForm(teamId: 10);
      expect(
        GoalVdLineContinuousStrength.cached(match, DateTime.now().toUtc()),
        isNull,
      );
      await service.getTeamForm(teamId: 11);
      final now = DateTime.now().toUtc();
      expect(GoalVdLineContinuousStrength.cached(match, until), isNull);
      expect(
        GoalVdLineContinuousStrength.cached(
          match,
          now.add(const Duration(hours: 1)),
        ),
        isNull,
      );
      final store = SmartBetSimulationShadowStore();
      final registration = SmartBetAnalysisRegistrationService(
        store: SmartBetAnalysisHistoryStore(),
        simulationCapture: SmartBetSimulationShadowCaptureService(store: store),
      );
      await registration.registerSelection(
        match: match,
        smartBet: const AnalysisResult(
          smartScore: 74,
          homeProbability: 50,
          drawProbability: 27,
          awayProbability: 23,
          expectedHomeGoals: 1.4,
          expectedAwayGoals: 1.0,
          goalProbability: 55,
          noGoalProbability: 45,
          over25Probability: 50,
          under25Probability: 50,
          dataConfidence: 76,
          prediction: '1',
          valueBet: '',
          risk: '',
          explanation: '',
        ),
        source: SmartBetAnalysisSource.analysis,
        smartBetMarket: 'X',
        smartBetProbabilityPercent: 27,
        recordedAt: now,
      );
      final snapshot = SmartBetSimulationShadowSnapshot.fromJson(
        store.snapshots.single.toJson(),
      );
      expect(calls, 2);
      expect(snapshot.continuousStrengthV1!.homeMatches, 3);
      expect(snapshot.continuousStrengthV1!.awayMatches, 3);
      expect(snapshot.originalProbabilities['X'], .27);
      expect(
        snapshot.continuousStrengthV1!.signs,
        GoalVdLineContinuousStrength.cached(match, now)!.signs,
      );
    },
  );
}
