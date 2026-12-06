import 'dart:math' as math;

import 'goalvdline_extra_observation_store.dart';
import 'goalvdline_rome_day_window.dart';

/// Offline diagnostic only. Never used to modify any official probability.
class GoalVdLineExtraTemporalReport {
  final int trainingCount;
  final int testCount;
  final int trainingDays;
  final int testDays;
  final double? rawBrier;
  final double? calibratedBrier;
  final double? baselineBrier;
  final String status;

  const GoalVdLineExtraTemporalReport({
    required this.trainingCount, required this.testCount,
    required this.trainingDays, required this.testDays,
    required this.status, this.rawBrier, this.calibratedBrier,
    this.baselineBrier,
  });
}

class GoalVdLineExtraTemporalValidation {
  const GoalVdLineExtraTemporalValidation();

  static DateTime _day(GoalVdLineExtraObservation r) =>
      GoalVdLineRomeDayWindow.dates(now: r.kickoff, windowDays: 1).first;

  double _logit(double p) {
    final q = p.clamp(0.001, 0.999).toDouble();
    return math.log(q / (1 - q));
  }

  double _adjust(double p, double offset) {
    if (p == 0 || p == 1) return p;
    return 1 / (1 + math.exp(-(_logit(p) + offset)));
  }

  GoalVdLineExtraTemporalReport evaluate(
    Iterable<GoalVdLineExtraObservation> records, {
    required String market, required int leagueId, DateTime? asOf,
  }) {
    final now = (asOf ?? DateTime.now()).toUtc();
    final unique = <String, GoalVdLineExtraObservation>{};
    final conflicts = <String>{};
    for (final r in records) {
      if (!r.valid || r.market != market || r.leagueId != leagueId ||
          r.recordedAt.isAfter(now) || r.resolvedAt == null ||
          r.resolvedAt!.isAfter(now)) continue;
      final previous = unique[r.key];
      if (previous != null &&
          (previous.probability != r.probability ||
           previous.correct != r.correct ||
           previous.kickoff != r.kickoff)) conflicts.add(r.key);
      unique.putIfAbsent(r.key, () => r);
    }
    for (final key in conflicts) {
      unique.remove(key);
    }
    final rows = unique.values.toList()
      ..sort((a, b) => a.kickoff.compareTo(b.kickoff));
    if (rows.map((r)=>r.version).toSet().length > 1 ||
        rows.map((r)=>r.fixtureId).toSet().length != rows.length) {
      return const GoalVdLineExtraTemporalReport(
        trainingCount: 0, testCount: 0, trainingDays: 0, testDays: 0,
        status: 'Selezionare una sola versione e partite distinte',
      );
    }
    final days = rows.map(_day).toSet().toList()..sort();
    if (days.length < 21 || rows.length < 150) {
      return const GoalVdLineExtraTemporalReport(
        trainingCount: 0, testCount: 0, trainingDays: 0, testDays: 0,
        status: 'Campione temporale insufficiente',
      );
    }
    final split = days[(days.length * 0.7).floor()];
    final test = rows.where((r) => !_day(r).isBefore(split)).toList();
    // Training outcomes must have been known before the earliest test forecast.
    final cutoff = test.map((r) => r.recordedAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final train = rows.where((r) =>
      _day(r).isBefore(split) && r.resolvedAt!.isBefore(cutoff)).toList();
    final trainDays = train.map(_day).toSet().length;
    final testDays = test.map(_day).toSet().length;
    final eligible = train.length >= 100 && test.length >= 50 &&
        trainDays >= 14 && testDays >= 7 &&
        train.any((r) => r.correct == true) &&
        train.any((r) => r.correct == false);
    if (!eligible) {
      return GoalVdLineExtraTemporalReport(
        trainingCount: train.length, testCount: test.length,
        trainingDays: trainDays, testDays: testDays,
        status: 'Campione separato insufficiente',
      );
    }
    // Fit only an intercept with a fixed regularizer; no test-set tuning.
    var offset = 0.0;
    for (var i = 0; i < 30; i++) {
      var gradient = -10.0 * offset;
      var curvature = 10.0;
      for (final r in train) {
        final p = _adjust(r.probability, offset);
        gradient += (r.correct! ? 1 : 0) - p;
        curvature += p * (1 - p);
      }
      final step = gradient / curvature;
      offset = (offset + step).clamp(-3.0, 3.0).toDouble();
      if (step.abs() < 1e-8) break;
    }
    final baseline = (train.where((r) => r.correct!).length + 1) /
        (train.length + 2);
    double brier(double Function(GoalVdLineExtraObservation) forecast) {
      var sum = 0.0;
      for (final r in test) {
        final delta = forecast(r) - (r.correct! ? 1 : 0);
        sum += delta * delta;
      }
      return sum / test.length;
    }
    return GoalVdLineExtraTemporalReport(
      trainingCount: train.length, testCount: test.length,
      trainingDays: trainDays, testDays: testDays,
      rawBrier: brier((r) => r.probability),
      calibratedBrier: brier((r) => _adjust(r.probability, offset)),
      baselineBrier: brier((_) => baseline),
      status: 'Diagnostica fuori campione; nessuna promozione automatica',
    );
  }
}
