import 'dart:math' as math;

import '../models/analysis_result.dart';

typedef GoalVdLineScore = ({int home, int away, double probability});

/// Joint result/total/both-score table. Scores in the same cell share
/// a multiplier, so the iterative fit works on 30 cells, not every score.
class GoalVdLineScoreDistribution {
  const GoalVdLineScoreDistribution._();

  static List<double> poisson(double mean) {
    if (!mean.isFinite || mean < 0 || mean > 12) {
      throw ArgumentError.value(mean, 'mean');
    }
    final terms = [math.exp(-mean)];
    var sum = terms.first;
    for (var n = 1; n <= 64 && sum < 1 - 1e-12; n++) {
      final term = terms.last * mean / n;
      terms.add(term);
      sum += term;
    }
    return terms;
  }

  /// xG score distribution independent of the model's 1/X/2 prediction.
  static List<double> resultPrior(double home, double away) {
    final h = poisson(home), a = poisson(away);
    final totals = List.filled(3, 0.0);
    for (var i = 0; i < h.length; i++) {
      for (var j = 0; j < a.length; j++) {
        totals[_side(i, j)] += h[i] * a[j];
      }
    }
    final sum = totals.reduce((x, y) => x + y);
    return [for (final p in totals) p / sum];
  }

  /// Fixed equal-weight alternative to the five legacy strength buckets.
  /// Largest-remainder rounding preserves the 100-point 1/X/2 total.
  static List<int> pooledResult({
    required List<int> strength,
    required double home,
    required double away,
  }) {
    if (strength.length != 3 ||
        strength.any((v) => v < 0 || v > 100) ||
        strength.reduce((a, b) => a + b) != 100 ||
        home <= 0 ||
        away <= 0 ||
        !home.isFinite ||
        !away.isFinite ||
        home > 12 ||
        away > 12) {
      return strength;
    }
    final prior = resultPrior(home, away);
    final raw = [
      for (var i = 0; i < 3; i++) (strength[i] + 100 * prior[i]) / 2,
    ];
    final rounded = [for (final p in raw) p.floor()];
    final order = [0, 1, 2]
      ..sort((a, b) {
        final comparison = (raw[b] - rounded[b]).compareTo(raw[a] - rounded[a]);
        return comparison == 0 ? a.compareTo(b) : comparison;
      });
    final extra = 100 - rounded.reduce((a, b) => a + b);
    for (final i in order.take(extra)) {
      rounded[i]++;
    }
    return rounded;
  }

  static int _side(int h, int a) => h > a
      ? 0
      : h == a
      ? 1
      : 2;
  static int _cell(int h, int a) =>
      10 * _side(h, a) + 2 * (h + a - 1).clamp(0, 4) + (h > 0 && a > 0 ? 1 : 0);

  static final _sideIndex = List.generate(30, (i) => i ~/ 10);
  static final _over15Index = List.generate(30, (i) => i ~/ 2 % 5 >= 1 ? 1 : 0);
  static final _over25Index = List.generate(30, (i) => i ~/ 2 % 5 >= 2 ? 1 : 0);
  static final _bothIndex = List.generate(30, (i) => i % 2);

  /// No odds, classifications or realized results enter this calculation.
  /// Missing marginals (0/0) are distinct from a measured zero (0/100).
  static List<GoalVdLineScore> fit(AnalysisResult r) {
    final home = r.expectedHomeGoals, away = r.expectedAwayGoals;
    if (!home.isFinite ||
        !away.isFinite ||
        home <= 0 ||
        away <= 0 ||
        home > 12 ||
        away > 12) {
      return const [];
    }
    final h = poisson(home), a = poisson(away);
    final raw = List.filled(30, 0.0);
    for (var i = 0; i < h.length; i++) {
      for (var j = 0; j < a.length; j++) {
        raw[_cell(i, j)] += h[i] * a[j];
      }
    }
    final values = raw.toList();
    final sides = [r.homeProbability, r.drawProbability, r.awayProbability];
    final sum = sides.reduce((x, y) => x + y);
    if (sides.any((p) => p < 0 || p > 100) ||
        (sum != 0 && (sum - 100).abs() > 1)) {
      return const [];
    }
    final constraints = <(List<int>, List<double>)>[];
    if (sum > 0) {
      constraints.add((_sideIndex, [for (final p in sides) p / sum]));
    }
    // Older callers supply just the positive or negative side. Do not
    // constrain an unreported line to the prior when fitting the others.
    for (final (p, q, index) in [
      (r.over15Probability, r.under15Probability, _over15Index),
      (r.over25Probability, r.under25Probability, _over25Index),
      (r.goalProbability, r.noGoalProbability, _bothIndex),
    ]) {
      if (p == 0 && q == 0) continue;
      if (p < 0 ||
          q < 0 ||
          p > 100 ||
          q > 100 ||
          (p > 0 && q > 0 && p + q != 100)) {
        return const [];
      }
      final mass = p > 0 ? p / 100 : (100 - q) / 100;
      constraints.add((index, [1 - mass, mass]));
    }

    // Iterative proportional fitting preserves zero-mass impossible cells.
    // Abstain if an inconsistent input cannot be reconciled.
    var converged = false;
    for (var step = 0; step < 160; step++) {
      var error = 0.0;
      for (final (index, target) in constraints) {
        final factor = List.filled(target.length, 0.0);
        for (var i = 0; i < values.length; i++) {
          factor[index[i]] += values[i];
        }
        for (var k = 0; k < factor.length; k++) {
          error = math.max(error, (factor[k] - target[k]).abs());
          if (factor[k] == 0 && target[k] > 0) return const [];
          factor[k] = target[k] == 0 ? 0 : target[k] / factor[k];
        }
        for (var i = 0; i < values.length; i++) {
          values[i] *= factor[index[i]];
        }
      }
      if (error < 1e-8) {
        converged = true;
        break;
      }
    }
    if (!converged) return const [];
    final grid = <GoalVdLineScore>[];
    for (var i = 0; i < h.length; i++) {
      for (var j = 0; j < a.length; j++) {
        final c = _cell(i, j);
        if (values[c] > 0) {
          grid.add((
            home: i,
            away: j,
            probability: h[i] * a[j] * values[c] / raw[c],
          ));
        }
      }
    }
    return grid;
  }
}
