// Offline comparison only. Keep the diagnostic export outside the repository.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/services/goalvdline_result_learning.dart';
import 'package:smartbet_ai_new/services/goalvdline_score_distribution.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_market_settlement.dart';
import 'package:smartbet_ai_new/services/smartbet_market_probability_service.dart';
import 'package:smartbet_ai_new/services/smartbet_simulation_shadow_store.dart';
import 'package:smartbet_ai_new/services/smartbet_x_premium_service.dart';

void main() {
  test('Time-separated replay of joint probabilities and 1X2', () {
    final data = jsonDecode(
      File(const String.fromEnvironment('DATA')).readAsStringSync(),
    );
    final end = DateTime.parse(data['generatedAtUtc']);
    final cutoff = DateTime.parse(const String.fromEnvironment('CUTOFF'));
    expect(cutoff.isUtc, isTrue);
    final history = [
      for (final entry in data['data']['analysisHistory'])
        SmartBetAnalysisRecord.fromJson(entry, observedAtLoad: end)!,
    ];
    final snapshots = [
      for (final entry in data['data']['matchSimulationSnapshots'])
        SmartBetSimulationShadowSnapshot.fromJson(entry),
    ];
    final rows = GoalVdLineResultLearning.collect(
      history: history,
      snapshots: snapshots,
      asOf: end,
    );
    _origins(snapshots, rows, cutoff, end);
    for (final split in [false, true]) {
      for (final common in [false, true]) {
        final groups = GoalVdLineResultLearning.evaluate(
          commonFixtures: common,
          splitResult: split,
          history: history,
          snapshots: snapshots,
          cutoff: cutoff,
          asOf: end,
        );
        if (common) expect(groups.map((g) => g.available).toSet().length, 1);
        stdout.writeln('split=$split common=$common');
        for (final g in groups) {
          final a = g.original, b = g.candidate;
          stdout.writeln(
            '${g.engine.name}: train=${g.training} eligible=${g.available} n=${a.count} days=${g.days} '
            'hits=${a.hits}/${b.hits} Brier=${a.brier}/${b.brier} logLoss=${a.logLoss}/${b.logLoss} '
            'fixed=${g.fixed} introduced=${g.introduced} actualDraws=${g.draws} drawPicks=${a.drawChoices}/${b.drawChoices} '
            'drawBrier=${a.drawBrier}/${b.drawBrier} constant=${g.constantDrawBrier} auc=${a.drawAuc}/${b.drawAuc} '
            'expectedX=${a.expectedDraws}/${b.expectedDraws} halves=${g.firstGain}/${g.secondGain} stable=${g.consistent}',
          );
        }
      }
    }
    // Draw discrimination on the same fixtures, independent of top-sign
    // accuracy. AUC counts equal draw probabilities as half a success.
    final training = GoalVdLineResultLearning.collect(
      history: history,
      snapshots: snapshots,
      asOf: cutoff.subtract(const Duration(microseconds: 1)),
    );
    final used = training.map((r) => r.id).toSet();
    final later = rows.where(
      (r) => !r.captured.isBefore(cutoff) && !used.contains(r.id),
    );
    final common = <int, int>{};
    for (final r in later) {
      common[r.id] = (common[r.id] ?? 0) + 1;
    }
    for (final engine in SmartBetAnalysisEngine.values) {
      final train = training.where((r) => r.engine == engine).toList();
      final testRows = later
          .where(
            (r) =>
                r.engine == engine &&
                common[r.id] == SmartBetAnalysisEngine.values.length,
          )
          .toList();
      if (train.isEmpty || testRows.isEmpty) continue;
      final rate = train.where((r) => r.outcome == 1).length / train.length;
      final draws = <double>[], others = <double>[];
      double error = 0, baseline = 0;
      for (final r in testRows) {
        final p = r.original[1];
        final y = r.outcome == 1 ? 1.0 : 0.0;
        (y == 1 ? draws : others).add(p);
        error += (p - y) * (p - y);
        baseline += (rate - y) * (rate - y);
      }
      if (draws.isEmpty || others.isEmpty) continue;
      final sorted = [...testRows]
        ..sort((a, b) => a.original[1].compareTo(b.original[1]));
      int negatives = 0;
      double wins = 0;
      for (int start = 0; start < sorted.length;) {
        int next = start, positivesAtScore = 0, negativesAtScore = 0;
        while (next < sorted.length &&
            sorted[next].original[1] == sorted[start].original[1]) {
          if (sorted[next].outcome == 1) {
            positivesAtScore++;
          } else {
            negativesAtScore++;
          }
          next++;
        }
        wins += positivesAtScore * (negatives + negativesAtScore / 2);
        negatives += negativesAtScore;
        start = next;
      }
      double avg(List<double> v) => v.reduce((a, b) => a + b) / v.length;
      stdout.writeln(
        'Draw ${engine.name} n=${testRows.length} '
        'pOnDraw=${avg(draws)} pOnOther=${avg(others)} '
        'auc=${wins / (draws.length * others.length)} '
        'brier=${error / testRows.length} constant=${baseline / testRows.length}',
      );
    }
    // Apply the current X Premium rules to the recorded inputs, without
    // assuming the user actually opened this screen for those fixtures.
    final xPremium = <SmartBetXPremiumAssessment>[];
    for (final pooled in [false, true]) {
      stdout.writeln('pooled=$pooled');
      final full = _Comparison(), later = _Comparison();
      for (final r in rows.where(
        (r) => r.engine == SmartBetAnalysisEngine.smartBet,
      )) {
        final s = r.snapshot!;
        final p = s.originalProbabilities;
        int percent(String k) => (100 * p[k]!).round();
        if (![
          '1',
          'X',
          '2',
          'GOAL',
          'NO GOAL',
          'OVER 1.5',
          'UNDER 1.5',
          'OVER 2.5',
          'UNDER 2.5',
        ].every(p.containsKey)) {
          continue;
        }
        final signs = !pooled
            ? [percent('1'), percent('X'), percent('2')]
            : GoalVdLineScoreDistribution.pooledResult(
                strength: [percent('1'), percent('X'), percent('2')],
                home: s.expectedHomeGoals,
                away: s.expectedAwayGoals,
              );
        final a = AnalysisResult(
          smartScore: 1,
          dataConfidence: (100 * s.dataQuality).round(),
          homeProbability: signs[0],
          drawProbability: signs[1],
          awayProbability: signs[2],
          goalProbability: percent('GOAL'),
          noGoalProbability: percent('NO GOAL'),
          over15Probability: percent('OVER 1.5'),
          under15Probability: percent('UNDER 1.5'),
          over25Probability: percent('OVER 2.5'),
          under25Probability: percent('UNDER 2.5'),
          expectedHomeGoals: s.expectedHomeGoals,
          expectedAwayGoals: s.expectedAwayGoals,
          prediction: '',
          valueBet: '',
          risk: '',
          explanation: '',
        );
        if (!pooled &&
            !r.captured.isBefore(cutoff) &&
            !used.contains(r.id) &&
            s.expectedHomeGoals <= 6 &&
            s.expectedAwayGoals <= 6) {
          xPremium.add(
            const SmartBetXPremiumService().assess(
              fixtureId: r.id,
              analysis: a,
            ),
          );
        }
        full.add(a, p, r);
        if (!r.captured.isBefore(cutoff)) later.add(a, p, r);
      }
      for (final c in [full, later]) {
        stdout.writeln(
          'SmartBet ${c.games} inconsistent=${c.before}/${c.after} unavailable=${c.missing}',
        );
        stdout.writeln(
          '1X2 hits=${c.oldHits}/${c.newHits} Brier=${c.oldBrier / c.games}/${c.newBrier / c.games}',
        );
        for (final e in c.metrics.entries) {
          final v = e.value;
          stdout.writeln(
            '${e.key}: n=${v.n} Brier=${v.old / v.n}/${v.updated / v.n}',
          );
        }
        expect(c.after, 0);
        expect(c.games, greaterThan(c.missing));
      }
    }
    final above = xPremium.where(
      (r) =>
          (r.simulatedDraw ?? 0) >=
          SmartBetXPremiumService.minimumDrawProbability,
    );
    stdout.writeln(
      'X Premium screening n=${xPremium.length} '
      'unmeasured=${xPremium.where((r) => r.dataQuality == null).length} '
      'above=${above.length} priority=${above.where((r) => r.priority).length}',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}

class _Metric {
  int n = 0;
  double old = 0, updated = 0;
  void add(double original, double proposed, double y) {
    n++;
    old += (original - y) * (original - y);
    updated += (proposed - y) * (proposed - y);
  }
}

class _Comparison {
  int oldHits = 0, newHits = 0;
  double oldBrier = 0, newBrier = 0;
  int games = 0, missing = 0, before = 0, after = 0;
  final metrics = <String, _Metric>{};
  void add(
    AnalysisResult a,
    Map<String, double> p,
    GoalVdLineResultSample row,
  ) {
    final markets = SmartBetMarketProbabilityService.extendedMarkets.where(
      p.containsKey,
    );
    final combos = markets.where(
      (k) => k.startsWith('1 + ') || k.startsWith('2 + '),
    );
    games++;
    final updated = [
      a.homeProbability / 100,
      a.drawProbability / 100,
      a.awayProbability / 100,
    ];
    final original = row.original;
    if (GoalVdLineResultMetrics.leadingSign(original) == row.outcome) oldHits++;
    if (GoalVdLineResultMetrics.leadingSign(updated) == row.outcome) newHits++;
    for (var i = 0; i < 3; i++) {
      final y = row.outcome == i ? 1 : 0;
      oldBrier += (original[i] - y) * (original[i] - y);
      newBrier += (updated[i] - y) * (updated[i] - y);
    }
    if (combos.any((k) => p[k]! > p[k[0]]! + 1e-8)) before++;
    final estimates = {
      for (final k in markets)
        k: SmartBetMarketProbabilityService.estimateFor(a, k),
    };
    if (estimates.values.any((v) => v == null)) {
      missing++;
      return;
    }
    if (combos.any(
      (k) => estimates[k]! / 100 > updated[k[0] == '1' ? 0 : 2] + 1e-8,
    )) {
      after++;
    }
    for (final k in markets) {
      final result = SmartBetAnalysisMarketSettlement.evaluate(
        market: k,
        homeGoals: row.score.home,
        awayGoals: row.score.away,
      );
      if (result == SmartBetAnalysisSettlement.unsupported) continue;
      final key = combos.contains(k)
          ? 'single result + total'
          : k.contains(' + ')
          ? 'other combinations'
          : k.contains(' O ')
          ? 'OR'
          : k.contains('SEGNA') || k.contains('+ GOL')
          ? 'team'
          : 'totals';
      for (final group in ['all', key]) {
        (metrics[group] ??= _Metric()).add(
          p[k]!,
          estimates[k]! / 100,
          result == SmartBetAnalysisSettlement.correct ? 1 : 0,
        );
      }
    }
  }
}

/// Historical compatibility check only. An advanced forecast can have the
/// same vector. Never use these patterns to populate missing provenance.
void _origins(
  List<SmartBetSimulationShadowSnapshot> snapshots,
  List<GoalVdLineResultSample> rows,
  DateTime cutoff,
  DateTime end,
) {
  final smart =
      snapshots
          .where((s) => s.engine == 'SMARTBET' && !s.capturedAt.isAfter(end))
          .toList()
        ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  final last = smart.where((s) => s.dataQuality > 0).lastOrNull?.capturedAt;
  final verified = rows.where(
    (r) =>
        r.engine == SmartBetAnalysisEngine.smartBet &&
        !r.captured.isBefore(cutoff),
  );
  const patterns = [
    [65, 20, 15],
    [52, 26, 22],
    [38, 30, 32],
    [25, 23, 52],
    [15, 20, 65],
  ];
  int index(SmartBetSimulationShadowSnapshot s) {
    final p = s.originalProbabilities;
    return patterns.indexWhere(
      (v) => [
        for (final k in ['1', 'X', '2']) p[k] ?? double.nan,
      ].asMap().entries.every((e) => (e.value * 100 - v[e.key]).abs() < 1e-8),
    );
  }

  void report(String label, Iterable<SmartBetSimulationShadowSnapshot> group) {
    final origins = <String, int>{};
    for (final r in group) {
      origins.update(r.origin.source.name, (n) => n + 1, ifAbsent: () => 1);
    }
    stdout.writeln(
      'origin $label n=${group.length} provenance=$origins '
      'unmeasured=${group.where((s) => s.dataQuality == 0).length} '
      'zeroAndPattern=${group.where((s) => s.dataQuality == 0 && index(s) >= 0).length} '
      'measuredAndPattern=${group.where((s) => s.dataQuality > 0 && index(s) >= 0).length}',
    );
  }

  if (last != null) {
    stdout.writeln('origin lastPositive=$last');
    report(
      'throughLastPositive',
      smart.where((s) => !s.capturedAt.isAfter(last)),
    );
    report('afterLastPositive', smart.where((s) => s.capturedAt.isAfter(last)));
  }
  report('period', smart.where((s) => !s.capturedAt.isBefore(cutoff)));
  report('settled', verified.map((r) => r.snapshot!));
  for (var i = 0; i < patterns.length; i++) {
    final group = verified.where((r) => index(r.snapshot!) == i);
    final counts = [
      for (var y = 0; y < 3; y++) group.where((r) => r.outcome == y).length,
    ];
    stdout.writeln(
      'origin pattern=${patterns[i]} n=${group.length} observed=$counts',
    );
  }
}
