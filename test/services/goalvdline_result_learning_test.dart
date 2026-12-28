import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_result_learning.dart';
import 'package:smartbet_ai_new/services/goalvdline_rome_day_window.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_simulation_shadow_store.dart';

typedef _Engine = SmartBetAnalysisEngine;
final cutoff = DateTime.utc(2026, 11, 30, 23);
final end = DateTime.utc(2026, 12, 28);

SmartBetAnalysisRecord _row(
  int id,
  DateTime kickoff, {
  int home = 2,
  _Engine engine = _Engine.smartBet,
  String key = '1',
  DateTime? seen,
  DateTime? known,
  double? price,
  double? probability,
}) {
  final time = seen ?? kickoff.subtract(const Duration(hours: 2));
  final hit =
      key ==
      (home > 1
          ? '1'
          : home == 1
          ? 'X'
          : '2');
  return SmartBetAnalysisRecord(
    engine: engine,
    fixtureId: id,
    matchDate: kickoff,
    homeTeam: 'A',
    awayTeam: 'B',
    country: 'IT',
    league: 'League',
    market: key,
    probability: probability ?? (key == '1' ? 0.4 : 0.3),
    smartScore: null,
    confidence: null,
    classification: null,
    qualified: null,
    sources: const [],
    prospectiveEligible: true,
    status: hit ? SmartBetAnalysisStatus.correct : SmartBetAnalysisStatus.wrong,
    actualHomeGoals: home,
    actualAwayGoals: 1,
    firstSeenAt: time,
    lastSeenAt: time,
    resolvedAt: known ?? kickoff.add(const Duration(hours: 2)),
    quotedOdd: price,
  );
}

SmartBetSimulationShadowSnapshot _snapshot(
  int id,
  DateTime kickoff, {
  String engine = 'SMARTBET',
  List<int>? trial,
  bool complete = false,
  DateTime? seen,
}) => SmartBetSimulationShadowSnapshot(
  fixtureId: id,
  matchDate: kickoff,
  engine: engine,
  capturedAt: seen ?? kickoff.subtract(const Duration(hours: 2)),
  modelVersion: 'v1',
  dataQuality: 1,
  expectedHomeGoals: 1.6,
  expectedAwayGoals: 1.1,
  originalProbabilities: {
    '1': .4,
    'X': .3,
    '2': .3,
    if (complete) ...{'OVER 2.5': .45, 'GOAL': .52},
  },
  simulatedProbabilities: const {},
  unsupportedMarkets: const [],
  pooledResultV1: trial,
);

void main() {
  test(
    'Split learning ignores later results, late signals, prices and incomplete observations',
    () {
      final old = cutoff.subtract(const Duration(days: 2)),
          fresh = cutoff.add(const Duration(days: 2));
      GoalVdLineResultReport evaluate(int futureScore, double price) {
        final history = [
          for (var i = 1; i <= 120; i++)
            _row(i, old, price: price, home: i % 3),
          _row(121, old, known: cutoff),
          _row(122, fresh, home: futureScore),
          _row(123, fresh, home: 1),
          _row(124, fresh, home: 0),
          _row(125, fresh),
        ];
        final snapshots = [
          for (var i = 1; i <= 121; i++) _snapshot(i, old, complete: true),
          for (var i = 122; i <= 124; i++) _snapshot(i, fresh, complete: true),
          _snapshot(125, fresh),
        ];
        return GoalVdLineResultLearning.evaluate(
          history: history,
          snapshots: snapshots,
          cutoff: cutoff,
          asOf: end,
          splitResult: true,
        ).first;
      }

      final r = evaluate(2, 1.08);
      expect(r.training, 120);
      expect(r.available, 3);
      expect(r.candidate.count, 3);
      expect(r.formTrial.count, 0);
      expect(r.original.drawAuc, .5);
      expect(r.constantDrawBrier, closeTo(2 / 9, 1e-10));
      expect(
        r.candidate.expectedDraws,
        evaluate(1, 2.4).candidate.expectedDraws,
      );
      expect(r.candidate.brier, evaluate(2, 6.8).candidate.brier);
      expect(r.candidate.hits - r.original.hits, r.fixed - r.introduced);
    },
  );
  test('The two ancillary markets must share the original prediction time', () {
    final d = cutoff.add(const Duration(days: 2));
    final rows = [
      for (final k in ['1', 'X', '2', 'OVER 2.5', 'GOAL'])
        _row(
          1,
          d,
          engine: _Engine.metaAi,
          key: k,
          seen: k == 'GOAL' ? cutoff : null,
        ),
    ];
    final only = GoalVdLineResultLearning.collect(
      history: rows,
      snapshots: [],
      asOf: end,
    ).single;
    expect(only.splitInputs, isNull);
    expect(only.original, [.4, .3, .3]);
  });
  test(
    'Calendar boundary uses the Italian month, including daylight saving',
    () {
      expect(
        GoalVdLineRomeDayWindow.monthStart(DateTime.utc(2026, 11, 30, 23)),
        cutoff,
      );
      expect(
        GoalVdLineRomeDayWindow.monthStart(DateTime.utc(2026, 6, 30, 22)),
        DateTime.utc(2026, 6, 30, 22),
      );
      expect(
        GoalVdLineRomeDayWindow.monthStart(DateTime.utc(2026, 10, 30)),
        DateTime.utc(2026, 9, 30, 22),
      );
    },
  );
  test(
    'No lookahead, no duplicate votes, no prices and no backfilled trial',
    () {
      final old = cutoff.subtract(const Duration(days: 2)),
          fresh = cutoff.add(const Duration(days: 2));
      GoalVdLineResultReport evaluate(double price, int futureScore) {
        final history = [
          for (var i = 1; i <= 100; i++) _row(i, old, price: price, home: 0),
          _row(1, old, price: price, home: 0),
          _row(101, old, known: cutoff), // resolved exactly at split
          _row(102, fresh, home: futureScore),
          _row(103, fresh, home: futureScore),
          _row(104, fresh, known: end.add(const Duration(hours: 1))),
          _row(105, fresh), _row(105, fresh, home: 0),
          _row(106, fresh), _row(107, fresh), _row(108, fresh, seen: fresh),
          _row(109, fresh), _row(109, fresh.add(const Duration(hours: 1))),
        ];
        final snapshots = [
          for (var i = 1; i <= 101; i++) _snapshot(i, old),
          _snapshot(102, fresh, trial: [30, 25, 45]),
          _snapshot(102, fresh),
          _snapshot(103, fresh),
          _snapshot(104, fresh),
          _snapshot(105, fresh),
          _snapshot(106, fresh.add(const Duration(days: 1))),
          _snapshot(107, fresh, seen: old),
          _snapshot(108, fresh),
          _snapshot(109, fresh),
        ];
        return GoalVdLineResultLearning.evaluate(
          history: history,
          snapshots: snapshots,
          cutoff: cutoff,
          asOf: end,
        ).first;
      }

      final r = evaluate(1.05, 0);
      expect(r.training, 100);
      expect(r.available, 2);
      expect(r.days, 1);
      expect(r.original.hits, 0);
      expect(r.candidate.hits, 2);
      expect(r.original.expectedDraws, closeTo(.6, 1e-10));
      expect(r.original.drawChoices, 0);
      expect(r.fixed, 2);
      expect(r.introduced, 0);
      expect(evaluate(1.05, 2).introduced, 2);
      expect(r.recordedTrial.count, 1);
      expect(r.recordedOriginal.hits, 0);
      expect(r.recordedTrial.hits, 1);
      expect(r.consistent, isFalse);
      expect(evaluate(6.6, 0).candidate.brier, r.candidate.brier);
      expect(evaluate(6.6, 2).candidate.hits, 0);
    },
  );
  test(
    'Common comparison requires three signs at one time and four engines',
    () {
      final kickoff = cutoff.add(const Duration(days: 1));
      final rows = [
        for (final engine in [_Engine.simulator, _Engine.metaAi])
          for (final k in ['1', 'X', '2']) ...[
            _row(1, kickoff, key: k, engine: engine),
            _row(
              2,
              kickoff,
              key: k,
              engine: engine,
              seen: k == '2' && engine == _Engine.simulator ? cutoff : null,
            ),
            _row(3, kickoff, key: k, engine: engine),
          ],
        _row(3, kickoff, key: '1', engine: _Engine.metaAi, probability: .45),
      ];
      final snapshots = [
        for (var i = 1; i <= 3; i++) ...[
          _snapshot(i, kickoff),
          _snapshot(i, kickoff, engine: 'DIEGO'),
        ],
      ];
      final results = GoalVdLineResultLearning.evaluate(
        history: rows,
        snapshots: snapshots,
        cutoff: cutoff,
        asOf: end,
        commonFixtures: true,
      );
      expect(results, hasLength(4));
      expect(results.map((e) => e.available), everyElement(1));
      expect(results.map((e) => e.candidate.count), everyElement(0));
      expect(
        GoalVdLineResultLearning.vector({'1': .8, 'X': .3, '2': .1}),
        isNull,
      );
    },
  );
  test(
    'Trial snapshot is versioned, immutable and optional on old archives',
    () {
      final list = [40, 25, 35];
      final s = _snapshot(10, end, trial: list);
      list[0] = 10;
      expect(
        SmartBetSimulationShadowSnapshot.fromJson(s.toJson()).pooledResultV1,
        [40, 25, 35],
      );
      expect(_snapshot(10, end).toJson(), isNot(contains('pooledResultV1')));
      expect(
        () => _snapshot(10, end, trial: [80, 30, 30]),
        throwsArgumentError,
      );
      expect(
        () => _snapshot(10, end, trial: [40, 30, 30], engine: 'DIEGO'),
        throwsArgumentError,
      );
    },
  );
}
