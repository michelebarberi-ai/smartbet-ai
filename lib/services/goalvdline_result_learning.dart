import 'dart:math' as math;

import '../ai/goalvdline_split_result.dart';
import 'goalvdline_prediction_quality.dart';
import 'goalvdline_rome_day_window.dart';
import 'goalvdline_score_distribution.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_simulation_shadow_store.dart';

typedef GoalVdLineObservedResult = ({
  int home,
  int away,
  DateTime kickoff,
  DateTime known,
});
typedef _Key = (SmartBetAnalysisEngine, int);

/// A complete pre-match vector, without any price or market selection.
class GoalVdLineResultSample {
  final int id;
  final SmartBetAnalysisEngine engine;
  final DateTime captured;
  final GoalVdLineObservedResult score;
  final List<double> original;
  final List<double>? prior;
  final SmartBetSimulationShadowSnapshot? snapshot;
  final GoalVdLineSignInputs? splitInputs;

  const GoalVdLineResultSample._(
    this.id,
    this.engine,
    this.captured,
    this.score,
    this.original,
    this.prior,
    this.snapshot,
    this.splitInputs,
  );
  int get outcome => score.home > score.away
      ? 0
      : score.home == score.away
      ? 1
      : 2;
}

class GoalVdLineResultLearning {
  static const labels = ['1', 'X', '2'];
  static const modelVersion = 'B97_RESULT_RIDGE_V1';
  static const minTraining = 100;

  static List<double>? vector(Map<String, double> markets) {
    final p = [for (final k in labels) markets[k] ?? double.nan];
    if (p.any((v) => !v.isFinite || v < 0 || v > 1)) return null;
    final sum = p.reduce((x, y) => x + y);
    if ((sum - 1).abs() > 0.0100001) return null;
    return [for (final v in p) v / sum];
  }

  /// First full observation by fixture and engine. Never piece together
  /// signs observed at different instants, even on the same day.
  static List<GoalVdLineResultSample> collect({
    required Iterable<SmartBetAnalysisRecord> history,
    required Iterable<SmartBetSimulationShadowSnapshot> snapshots,
    required DateTime asOf,
  }) {
    final scores = <int, GoalVdLineObservedResult>{};
    final conflicts = <int>{};
    final groups = <_Key, Map<DateTime, Map<String, double>>>{};
    for (final r in history) {
      if (!GoalVdLinePredictionQuality.resolvedBy(r, asOf)) continue;
      final id = r.fixtureId, known = r.outcomeKnownBy!.toUtc();
      final previous = scores[id];
      final score = (
        home: r.actualHomeGoals!,
        away: r.actualAwayGoals!,
        kickoff: r.matchDate.toUtc(),
        known: known,
      );
      if (previous != null &&
          (previous.home != score.home ||
              previous.away != score.away ||
              previous.kickoff != score.kickoff)) {
        conflicts.add(id);
      }
      if (previous == null || known.isBefore(previous.known)) {
        scores[id] = score;
      }
      if ((r.engine != SmartBetAnalysisEngine.simulator &&
              r.engine != SmartBetAnalysisEngine.metaAi) ||
          !(labels.contains(r.market) ||
              r.market == 'OVER 2.5' ||
              r.market == 'GOAL') ||
          r.probability == null) {
        continue;
      }
      final group = (groups[(r.engine, id)] ??= {})[r.firstSeenAt.toUtc()] ??=
          {};
      final p = r.probability!;
      group[r.market] = (group[r.market] ?? p) == p ? p : double.nan;
    }

    final rows = <_Key, GoalVdLineResultSample>{};
    void add(
      _Key key,
      DateTime captured,
      Map<String, double> markets, [
      SmartBetSimulationShadowSnapshot? s,
    ]) {
      final (engine, id) = key;
      final score = scores[id];
      if (score == null ||
          conflicts.contains(id) ||
          (s != null && s.matchDate.toUtc() != score.kickoff) ||
          !captured.isBefore(score.kickoff)) {
        return;
      }
      final p = vector(markets);
      if (p == null) return;
      final existing = rows[key];
      if (existing != null && !captured.isBefore(existing.captured)) return;
      List<double>? prior;
      if (engine == SmartBetAnalysisEngine.smartBet) {
        if (s == null || s.expectedHomeGoals > 12 || s.expectedAwayGoals > 12) {
          return;
        }
        prior = GoalVdLineScoreDistribution.resultPrior(
          s.expectedHomeGoals,
          s.expectedAwayGoals,
        );
      }
      rows[key] = GoalVdLineResultSample._(
        id,
        engine,
        captured,
        score,
        p,
        prior,
        s,
        GoalVdLineSignInputs.from(
          signs: p,
          over25: markets['OVER 2.5'],
          bothScore: markets['GOAL'],
          goalPrior: prior,
        ),
      );
    }

    for (final s in snapshots) {
      final engine = switch (s.engine) {
        'SMARTBET' => SmartBetAnalysisEngine.smartBet,
        'DIEGO' => SmartBetAnalysisEngine.diego,
        _ => null,
      };
      if (engine != null) {
        add(
          (engine, s.fixtureId),
          s.capturedAt.toUtc(),
          s.originalProbabilities,
          s,
        );
      }
    }
    for (final entry in groups.entries) {
      entry.value.forEach((time, values) => add(entry.key, time, values));
    }
    return rows.values.toList()..sort((a, b) {
      final c = a.captured.compareTo(b.captured);
      return c == 0 ? a.id.compareTo(b.id) : c;
    });
  }

  /// Freeze the cohort before the boundary, so later reschedules,
  /// conflicting observations and late settlements cannot rewrite training.
  static List<GoalVdLineResultReport> evaluate({
    required List<SmartBetAnalysisRecord> history,
    required List<SmartBetSimulationShadowSnapshot> snapshots,
    required DateTime cutoff,
    bool commonFixtures = false,
    bool splitResult = false,
    required DateTime asOf,
  }) {
    if (cutoff.isAfter(asOf)) throw ArgumentError('cutoff');
    final fullTraining = collect(
      history: history,
      snapshots: snapshots,
      asOf: cutoff.subtract(const Duration(microseconds: 1)),
    );
    final used = fullTraining.map((r) => r.id).toSet();
    bool usable(GoalVdLineResultSample r) =>
        !splitResult || r.splitInputs != null;
    final train = fullTraining.where(usable);
    final later = collect(history: history, snapshots: snapshots, asOf: asOf)
        .where(
          (r) =>
              !r.captured.isBefore(cutoff) && !used.contains(r.id) && usable(r),
        )
        .toList();
    final engines = <int, Set<SmartBetAnalysisEngine>>{};
    if (commonFixtures) {
      for (final row in later) {
        (engines[row.id] ??= {}).add(row.engine);
      }
    }
    return [
      for (final e in SmartBetAnalysisEngine.values)
        GoalVdLineResultReport._(
          e,
          splitResult,
          train.where((r) => r.engine == e).toList(),
          later
              .where(
                (r) =>
                    r.engine == e &&
                    (!commonFixtures ||
                        engines[r.id]?.length ==
                            SmartBetAnalysisEngine.values.length),
              )
              .toList(),
        ),
    ];
  }
}

class GoalVdLineResultReport {
  final SmartBetAnalysisEngine engine;
  final int training, available;
  final bool splitResult;
  final formOriginal = GoalVdLineResultMetrics();
  final formTrial = GoalVdLineResultMetrics();
  double _referenceError = 0;
  double get constantDrawBrier =>
      candidate.count == 0 ? double.nan : _referenceError / candidate.count;
  final original = GoalVdLineResultMetrics();
  final candidate = GoalVdLineResultMetrics();
  final recordedOriginal = GoalVdLineResultMetrics();
  final recordedTrial = GoalVdLineResultMetrics();
  final _days = <DateTime>{};
  int _fixed = 0, _introduced = 0, _draws = 0;
  int get fixed => _fixed;
  int get introduced => _introduced;
  int get draws => _draws;
  int get days => _days.length;
  final _halves = [0.0, 0.0];
  double? get firstGain =>
      candidate.count < 2 ? null : _halves.first / (candidate.count ~/ 2);
  double? get secondGain =>
      candidate.count < 2 ? null : _halves.last / ((candidate.count + 1) ~/ 2);
  bool get consistent =>
      (!splitResult ||
          (candidate.drawBrier < original.drawBrier &&
              candidate.drawBrier < constantDrawBrier &&
              candidate.drawAuc > 0.5)) &&
      candidate.count >= 100 &&
      days >= 14 &&
      original.brier - candidate.brier >= .002 &&
      firstGain! >= .001 &&
      secondGain! >= .001 &&
      original.hits <= candidate.hits &&
      original.logLoss >= candidate.logLoss;

  GoalVdLineResultReport._(
    this.engine,
    this.splitResult,
    List<GoalVdLineResultSample> train,
    List<GoalVdLineResultSample> test,
  ) : training = train.length,
      available = test.length {
    // Score only trials already stored at capture time. No backfill.
    for (final r in test) {
      final form = r.snapshot?.continuousStrengthV1;
      if (form != null) {
        formOriginal._add(r.original, r.outcome);
        formTrial._add(form.signs, r.outcome);
      }
      final frozen = r.snapshot?.pooledResultV1;
      if (frozen == null) continue;
      recordedOriginal._add(r.original, r.outcome);
      recordedTrial._add([for (final v in frozen) v / 100], r.outcome);
    }
    if (training < GoalVdLineResultLearning.minTraining) return;
    final rate = train.where((r) => r.outcome == 1).length / train.length;
    final model = splitResult ? null : _ResultModel(train);
    final split = splitResult
        ? GoalVdLineSplitResult.fit([
            for (final r in train) (inputs: r.splitInputs!, outcome: r.outcome),
          ])
        : null;
    if (splitResult && split == null) return;
    for (final (i, row) in test.indexed) {
      _days.add(
        GoalVdLineRomeDayWindow.dates(
          now: row.score.kickoff,
          windowDays: 1,
        ).single,
      );
      final predicted =
          model?.predict(row) ?? split!.predict(row.splitInputs!)!;
      final difference = rate - (row.outcome == 1 ? 1.0 : 0.0);
      _referenceError += difference * difference;
      final wasCorrect =
          GoalVdLineResultMetrics.leadingSign(row.original) == row.outcome;
      final nowCorrect =
          GoalVdLineResultMetrics.leadingSign(predicted) == row.outcome;
      if (wasCorrect && !nowCorrect) _introduced++;
      if (!wasCorrect && nowCorrect) _fixed++;
      if (row.outcome == 1) _draws++;
      final before = original._add(row.original, row.outcome);
      final after = candidate._add(predicted, row.outcome);
      _halves[i < test.length ~/ 2 ? 0 : 1] += before - after;
    }
  }
}

class GoalVdLineResultMetrics {
  double _error = 0, _loss = 0;
  int _count = 0, _hits = 0;
  int get count => _count;
  int get hits => _hits;
  double _drawError = 0;
  double get drawBrier => count == 0 ? double.nan : _drawError / count;
  final _drawScores = <(double, bool)>[];
  double get drawAuc {
    final sorted = List.of(_drawScores)..sort((a, b) => a.$1.compareTo(b.$1));
    var negatives = 0;
    var wins = 0.0;
    for (var i = 0; i < sorted.length;) {
      var j = i, positive = 0, negative = 0;
      while (j < sorted.length && sorted[j].$1 == sorted[i].$1) {
        if (sorted[j].$2) {
          positive++;
        } else {
          negative++;
        }
        j++;
      }
      wins += positive * (negatives + negative / 2);
      negatives += negative;
      i = j;
    }
    final pairs = negatives * (sorted.length - negatives);
    return pairs == 0 ? double.nan : wins / pairs;
  }

  double _expectedDraws = 0;
  double get expectedDraws => _expectedDraws;
  int _drawChoices = 0;
  int get drawChoices => _drawChoices;
  // Stable tie-break in 1, X, 2 order across every engine.
  static int leadingSign(List<double> p) => p.indexOf(p.reduce(math.max));
  double get brier => count == 0 ? double.nan : _error / count;
  double get logLoss => count == 0 ? double.nan : _loss / count;
  double _add(List<double> p, int outcome) {
    var sum = 0.0;
    for (var i = 0; i < 3; i++) {
      final d = p[i] - (outcome == i ? 1 : 0);
      sum += d * d;
    }
    final diff = p[1] - (outcome == 1 ? 1 : 0);
    _drawError += diff * diff;
    _drawScores.add((p[1], outcome == 1));
    _expectedDraws += p[1];
    _error += sum;
    _loss -= math.log(math.max(1e-12, p[outcome]));
    final choice = leadingSign(p);
    if (choice == 1) _drawChoices++;
    if (choice == outcome) _hits++;
    _count++;
    return sum;
  }
}

/// Centre three-way scores around the smoothed historical base rate.
/// Ridge pulls coefficients towards the original model (1) and no xG
/// adjustment (0). An xG prior is available only on SmartBet snapshots.
class _ResultModel {
  final mean = List.filled(3, 0.0);
  final xg = List.filled(3, 0.0);
  final base = List.filled(3, 0.0);
  late final double originalWeight, priorWeight;
  _ResultModel(List<GoalVdLineResultSample> train) {
    for (final r in train) {
      base[r.outcome]++;
      for (var i = 0; i < 3; i++) {
        mean[i] += r.original[i] / train.length;
        xg[i] += (r.prior?[i] ?? 0) / train.length;
      }
    }
    for (var i = 0; i < 3; i++) {
      base[i] = (base[i] + 50 * mean[i]) / (train.length + 50);
    }
    double xx = 5, xq = 0, qq = 5, xy = 5, qy = 0;
    for (final r in train) {
      for (var i = 0; i < 3; i++) {
        final x = r.original[i] - mean[i], q = (r.prior?[i] ?? 0) - xg[i];
        final y = (i == r.outcome ? 1 : 0) - base[i];
        xx += x * x;
        xq += x * q;
        qq += q * q;
        xy += x * y;
        qy += q * y;
      }
    }
    final det = xx * qq - xq * xq;
    final w = math.max(0.0, (xy * qq - xq * qy) / det);
    final z = math.max(0.0, (qy * xx - xq * xy) / det);
    final scale = math.max(1.0, w + z);
    originalWeight = w / scale;
    priorWeight = z / scale;
  }
  List<double> predict(GoalVdLineResultSample row) {
    final v = [
      for (var i = 0; i < 3; i++)
        math.max(
          .005,
          base[i] +
              originalWeight * (row.original[i] - mean[i]) +
              priorWeight * ((row.prior?[i] ?? 0) - xg[i]),
        ),
    ];
    final sum = v.reduce((x, y) => x + y);
    return [for (final p in v) p / sum];
  }
}
