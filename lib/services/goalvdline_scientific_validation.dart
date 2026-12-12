import 'dart:math' as math;

import 'goalvdline_four_engine_study.dart';

/// B92 research-only evaluation of the existing paired native snapshots.
/// No network, odds, live selection, fitting or parameter promotion.
class GoalVdLineScientificValidation {
  const GoalVdLineScientificValidation();

  static const engineNames = ['smartBet', 'diego', 'simulator', 'metaAi'];
  static const minimumReferenceSamples = 30;
  static const epsilon = 1e-12;

  /// Each segment uses the same held-out fixture/market for all engines.
  /// Reference frequency uses only outcomes known strictly before prediction.
  /// Identical duplicate observations count once; conflicting keys are excluded.
  List<ScientificSegment> evaluate(
    Iterable<GoalVdLineFourEngineObservation> observations, {
    required DateTime asOf,
  }) {
    final unique = <String, GoalVdLineFourEngineObservation>{};
    final conflicts = <String>{};
    for (final row in observations) {
      final s = row.snapshot;
      if (!s.valid || !row.knownAt.isAfter(s.kickoff) ||
          row.knownAt.isAfter(asOf)) continue;
      final old = unique[s.key];
      if (old != null && !_same(old, row)) conflicts.add(s.key);
      unique.putIfAbsent(s.key, () => row);
    }
    for (final key in conflicts) {
      unique.remove(key);
    }
    final groups = <(String, String, String),
        List<GoalVdLineFourEngineObservation>>{};
    for (final row in unique.values) {
      final s = row.snapshot;
      (groups[(s.country, s.league, s.market)] ??= []).add(row);
    }
    final reports = <ScientificSegment>[];
    for (final entry in groups.entries) {
      final rows = entry.value
        ..sort((a, b) => a.snapshot.recordedAt.compareTo(b.snapshot.recordedAt));
      final resolved = List<GoalVdLineFourEngineObservation>.of(rows)
        ..sort((a, b) => a.knownAt.compareTo(b.knownAt));
      final all = List.generate(4, (_) => _Accumulator());
      final paired = List.generate(4, (_) => _Accumulator());
      final reference = _Accumulator();
      var cursor = 0;
      var historicalHits = 0;
      for (final row in rows) {
        while (cursor < resolved.length &&
            resolved[cursor].knownAt.isBefore(row.snapshot.recordedAt)) {
          if (resolved[cursor].hit) historicalHits++;
          cursor++;
        }
        for (var i = 0; i < 4; i++) {
          all[i].add(row.snapshot.probabilities[i], row.hit);
        }
        if (cursor < minimumReferenceSamples) continue;
        // Laplace-smoothed historical frequency; no current/future result.
        reference.add((historicalHits + 1) / (cursor + 2), row.hit);
        for (var i = 0; i < 4; i++) {
          paired[i].add(row.snapshot.probabilities[i], row.hit);
        }
      }
      reports.add(ScientificSegment(
        country: entry.key.$1, league: entry.key.$2, market: entry.key.$3,
        distinctDays: rows.map((r) =>
          r.snapshot.kickoff.toUtc().toIso8601String().substring(0, 10)).toSet().length,
        all: List.unmodifiable(all.map((a) => a.report())),
        paired: List.unmodifiable(paired.map((a) => a.report())),
        reference: reference.report(),
      ));
    }
    reports.sort((a, b) {
      final count = b.all.first.samples.compareTo(a.all.first.samples);
      if (count != 0) return count;
      return (a.country + '|' + a.league + '|' + a.market)
          .compareTo(b.country + '|' + b.league + '|' + b.market);
    });
    return List.unmodifiable(reports);
  }

  static bool _same(GoalVdLineFourEngineObservation a,
      GoalVdLineFourEngineObservation b) {
    final x = a.snapshot, y = b.snapshot;
    return a.hit == b.hit && a.knownAt == b.knownAt &&
        x.kickoff == y.kickoff && x.recordedAt == y.recordedAt &&
        x.country == y.country && x.league == y.league &&
        x.simulatorSource == y.simulatorSource &&
        List.generate(4, (i) => x.probabilities[i] == y.probabilities[i])
          .every((same) => same);
  }
}

class ScientificSegment {
  final String country, league, market;
  final int distinctDays;
  /// Engine order: SmartBet, Diego, dependent simulator, dependent Meta.
  final List<ScientificMetrics> all, paired;
  final ScientificMetrics reference;
  const ScientificSegment({required this.country, required this.league,
    required this.market, required this.distinctDays, required this.all,
    required this.paired, required this.reference});
  double get referenceCoverage => reference.samples / all.first.samples;
}

class ScientificMetrics {
  final int samples;
  final double? brier, logLoss, meanProbability, observedFrequency;
  final List<ScientificCalibrationBin> bins;
  const ScientificMetrics({required this.samples, required this.brier,
    required this.logLoss, required this.meanProbability,
    required this.observedFrequency, required this.bins});
  double? get calibrationGap => samples == 0 ? null :
      meanProbability! - observedFrequency!;
}

class ScientificCalibrationBin {
  final int index, samples;
  final double? meanProbability, observedFrequency;
  const ScientificCalibrationBin(this.index, this.samples,
    this.meanProbability, this.observedFrequency);
}

class _Accumulator {
  int count = 0, hits = 0;
  double brier = 0, logLoss = 0, sum = 0;
  final binCounts = List<int>.filled(10, 0);
  final binHits = List<int>.filled(10, 0);
  final binSums = List<double>.filled(10, 0);
  void add(double p, bool hit) {
    final y = hit ? 1.0 : 0.0;
    count++;
    if (hit) hits++;
    sum += p;
    brier += (p - y) * (p - y);
    final safe = p.clamp(GoalVdLineScientificValidation.epsilon,
        1 - GoalVdLineScientificValidation.epsilon).toDouble();
    logLoss -= math.log(hit ? safe : 1 - safe);
    final bin = math.min(9, (p * 10).floor());
    binCounts[bin]++;
    if (hit) binHits[bin]++;
    binSums[bin] += p;
  }
  ScientificMetrics report() => ScientificMetrics(
    samples: count, brier: count == 0 ? null : brier / count,
    logLoss: count == 0 ? null : logLoss / count,
    meanProbability: count == 0 ? null : sum / count,
    observedFrequency: count == 0 ? null : hits / count,
    bins: List.unmodifiable(List.generate(10, (i) => ScientificCalibrationBin(
      i, binCounts[i], binCounts[i] == 0 ? null : binSums[i] / binCounts[i],
      binCounts[i] == 0 ? null : binHits[i] / binCounts[i]))),
  );
}
