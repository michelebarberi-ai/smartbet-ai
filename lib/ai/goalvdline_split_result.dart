import 'dart:math' as math;

/// Two separate questions: draw or decisive game, then home or away
/// conditional on a winner. Inputs are pre-match, no odds or final scores.
class GoalVdLineSignInputs {
  final List<double> draw;
  final List<double> winner;
  GoalVdLineSignInputs._(List<double> x, List<double> w)
    : draw = List.unmodifiable(x),
      winner = List.unmodifiable(w);

  static double _logRatio(double a, double b) =>
      math.log(math.max(.001, a) / math.max(.001, b)).clamp(-4.0, 4.0);
  static GoalVdLineSignInputs? from({
    required List<double> signs,
    required double? over25,
    required double? bothScore,
    List<double>? goalPrior,
  }) {
    bool valid(List<double> v) =>
        v.length == 3 &&
        v.every((p) => p.isFinite && p >= 0 && p <= 1) &&
        (v.reduce((a, b) => a + b) - 1).abs() < 1e-8;
    if (!valid(signs) ||
        (goalPrior != null && !valid(goalPrior)) ||
        over25 == null ||
        bothScore == null ||
        [over25, bothScore].any((p) => !p.isFinite || p < 0 || p > 1)) {
      return null;
    }
    final h = signs[0], x = signs[1], a = signs[2];
    return GoalVdLineSignInputs._(
      [
        1,
        _logRatio(x, 1 - x) + math.log(3),
        3 * (.5 - over25),
        4 * (bothScore - over25),
        (h - a).abs(),
        if (goalPrior != null) 4 * (goalPrior[1] - x),
      ],
      [
        1,
        _logRatio(h, a),
        if (goalPrior != null) _logRatio(goalPrior[0], goalPrior[2]),
      ],
    );
  }
}

typedef GoalVdLineSignExample = ({GoalVdLineSignInputs inputs, int outcome});

class GoalVdLineSplitResult {
  static const modelVersion = 'B97_SPLIT_LOGIT_V1';
  final List<double> _draw, _winner;
  GoalVdLineSplitResult._(this._draw, this._winner);

  static GoalVdLineSplitResult? fit(List<GoalVdLineSignExample> observations) {
    if (observations.length < 100) return null;
    final counts = [0, 0, 0];
    final withGoals = observations.first.inputs.winner.length == 3;
    for (final r in observations) {
      if (r.outcome < 0 ||
          r.outcome > 2 ||
          (r.inputs.winner.length == 3) != withGoals) {
        return null;
      }
      counts[r.outcome]++;
    }
    if (counts.any((n) => n < 10)) return null;
    final draw = _fit(
      [
        for (final r in observations)
          (r.inputs.draw, r.outcome == 1 ? 1.0 : 0.0),
      ],
      [-math.log(3), .5, 0, 0, 0, if (withGoals) 0],
    );
    final winner = _fit([
      for (final r in observations)
        if (r.outcome != 1) (r.inputs.winner, r.outcome == 0 ? 1.0 : 0.0),
    ], withGoals ? [0, .5, .5] : [0, 1]);
    if (draw == null || winner == null) return null;
    return GoalVdLineSplitResult._(draw, winner);
  }

  List<double>? predict(GoalVdLineSignInputs inputs) {
    if (inputs.draw.length != _draw.length ||
        inputs.winner.length != _winner.length) {
      return null;
    }
    final draw = _sigmoid(inputs.draw, _draw);
    final winner = _sigmoid(inputs.winner, _winner);
    return [(1 - draw) * winner, draw, (1 - draw) * (1 - winner)];
  }

  static double _sigmoid(List<double> x, List<double> w) {
    var z = 0.0;
    for (var i = 0; i < x.length; i++) {
      z += x[i] * w[i];
    }
    return 1 / (1 + math.exp(-z.clamp(-20.0, 20.0)));
  }

  // Penalised logistic likelihood. At most six coefficients. The positive
  // diagonal penalty makes the Newton system positive definite even when
  // every observed forecast has the same value.
  static List<double>? _fit(
    List<(List<double>, double)> rows,
    List<double> prior,
  ) {
    final w = List.of(prior), n = w.length;
    for (var step = 0; step < 20; step++) {
      final a = List.generate(n, (_) => List.filled(n + 1, 0.0));
      for (var i = 0; i < n; i++) {
        final penalty = i == 0 ? 2.0 : 12.0;
        a[i][i] = penalty;
        a[i][n] = penalty * (prior[i] - w[i]);
      }
      for (final (x, y) in rows) {
        final p = _sigmoid(x, w), v = p * (1 - p);
        for (var i = 0; i < n; i++) {
          a[i][n] += x[i] * (y - p);
          for (var j = 0; j < n; j++) {
            a[i][j] += v * x[i] * x[j];
          }
        }
      }
      for (var k = 0; k < n; k++) {
        final pivot = a[k][k];
        if (!pivot.isFinite || pivot <= 0) return null;
        for (var j = k; j <= n; j++) {
          a[k][j] /= pivot;
        }
        for (var i = 0; i < n; i++) {
          if (i == k) continue;
          final factor = a[i][k];
          for (var j = k; j <= n; j++) {
            a[i][j] -= factor * a[k][j];
          }
        }
      }
      var delta = 0.0;
      for (var i = 0; i < n; i++) {
        if (!a[i][n].isFinite) return null;
        final update = a[i][n].clamp(-1.0, 1.0);
        w[i] += update;
        delta = math.max(delta, update.abs());
      }
      if (delta < 1e-8) return w;
    }
    return null;
  }
}
