import 'dart:math' as math;

import 'goalvdline_brain_memory.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

enum BrainLearningStatus { insufficientData, rejected, eligibleForShadowTrial }

class BrainLearningReport {
  final SmartBetAnalysisEngine engine;
  final String modelVersion, parameterVersion, country, league, market;
  final DateTime trainingCutoff, evaluatedAt;
  final int trainingSamples, trainingDays, validationSamples, validationDays;
  final double? trainingResidual, candidateShift, baselineBrier, candidateBrier;
  final double? baselineLogLoss, candidateLogLoss, earlyGain, recentGain;
  final BrainLearningStatus status;

  const BrainLearningReport({
    required this.engine, required this.modelVersion,
    required this.parameterVersion, required this.country,
    required this.league, required this.market,
    required this.trainingCutoff, required this.evaluatedAt,
    required this.trainingSamples, required this.trainingDays,
    required this.validationSamples, required this.validationDays,
    required this.status, this.trainingResidual, this.candidateShift,
    this.baselineBrier, this.candidateBrier, this.baselineLogLoss,
    this.candidateLogLoss, this.earlyGain, this.recentGain,
  });

  bool get allowedForLiveSelection => false;
  double? get improvement => baselineBrier == null || candidateBrier == null
      ? null : baselineBrier! - candidateBrier!;
}

/// One fixed binary calibration experiment per version and segment.
/// Never mutates original forecasts or promotes a live correction.
/// A stable predeclared cutoff is essential: don't tune it on the holdout.
class GoalVdLineIndividualLearning {
  const GoalVdLineIndividualLearning();
  static const experimentVersion = 'B92_INDIVIDUAL_RESIDUAL_V1';
  static const minimumTraining = 100;
  static const minimumValidation = 100;
  static const minimumTrainingDays = 30;
  static const minimumValidationDays = 30;
  static const minimumGain = .002;
  static const minimumHalfGain = .001;
  static const maximumShift = .08;

  Future<BrainLearningReport> reviewMemory({
    required SmartBetAnalysisEngine engine, required String modelVersion,
    required String parameterVersion, required String country,
    required String league, required String market,
    required DateTime trainingCutoff, required DateTime asOf,
  }) async {
    final rows = await BrainMemoryStore.instance.experiences(
      engine: engine, modelVersion: modelVersion,
      parameterVersion: parameterVersion, asOf: asOf,
    );
    return evaluate(rows, engine: engine, modelVersion: modelVersion,
      parameterVersion: parameterVersion, country: country, league: league,
      market: market, trainingCutoff: trainingCutoff, asOf: asOf);
  }

  BrainLearningReport evaluate(Iterable<BrainExperience> history, {
    required SmartBetAnalysisEngine engine, required String modelVersion,
    required String parameterVersion, required String country,
    required String league, required String market,
    required DateTime trainingCutoff, required DateTime asOf,
  }) {
    final m = normalizeAnalysisMarket(market);
    if (!trainingCutoff.isBefore(asOf) || !BrainForecast.supports(m) ||
        modelVersion.trim().isEmpty || parameterVersion.trim().isEmpty ||
        country.trim().isEmpty || league.trim().isEmpty) {
      throw ArgumentError('Invalid experiment scope or cutoff');
    }
    final seen = <int, BrainExperience>{};
    final conflicts = <int>{};
    for (final e in history) {
      final f = e.forecast, o = e.outcome;
      if (f.engine != engine || f.modelVersion != modelVersion ||
          f.parameterVersion != parameterVersion || f.country != country ||
          f.league != league || f.market != m || !o.knownAt.isBefore(asOf)) {
        continue;
      }
      final result = SmartBetAnalysisMarketSettlement.evaluate(
        market: m, homeGoals: o.homeGoals, awayGoals: o.awayGoals,
      );
      if (o.fixtureId != f.fixtureId || o.kickoff != f.kickoff ||
          result == SmartBetAnalysisSettlement.unsupported ||
          (result == SmartBetAnalysisSettlement.correct) != e.occurred) {
        conflicts.add(f.fixtureId);
        continue;
      }
      final old = seen[f.fixtureId];
      if (old != null && !_same(old, e)) conflicts.add(f.fixtureId);
      seen.putIfAbsent(f.fixtureId, () => e);
    }
    for (final id in conflicts) {
      seen.remove(id);
    }
    final train = seen.values.where((e) =>
      e.outcome.knownAt.isBefore(trainingCutoff)).toList();
    // Exclude games forecast before the freeze but resolved afterwards.
    final test = seen.values.where((e) =>
      e.forecast.recordedAt.isAfter(trainingCutoff)).toList()
      ..sort((a, b) {
        final time = a.forecast.recordedAt.compareTo(b.forecast.recordedAt);
        return time != 0 ? time :
          a.forecast.fixtureId.compareTo(b.forecast.fixtureId);
      });
    final trainingDays = _days(train), validationDays = _days(test);
    var status = BrainLearningStatus.insufficientData;
    double? residual, shift, baseBrier, newBrier, baseLog, newLog, early, recent;
    if (train.length >= minimumTraining &&
        test.length >= minimumValidation &&
        trainingDays >= minimumTrainingDays &&
        validationDays >= minimumValidationDays) {
      residual = train.fold<double>(0, (s, e) => s + e.residual) / train.length;
      // Regularized signed residual with a bounded shift. No causal inference.
      shift = (residual * train.length / (train.length + 100))
        .clamp(-maximumShift, maximumShift).toDouble();
      final baseline = _Scores(), candidate = _Scores();
      final first = _Scores(), second = _Scores();
      final middle = test.length ~/ 2;
      for (var i = 0; i < test.length; i++) {
        final e = test[i], p = test[i].forecast.probability;
        final adjusted = (p + shift).clamp(0, 1).toDouble();
        baseline.add(p, e.occurred);
        candidate.add(adjusted, e.occurred);
        final y = e.occurred ? 1.0 : 0.0;
        final gain = (p - y) * (p - y) - (adjusted - y) * (adjusted - y);
        (i < middle ? first : second).addGain(gain);
      }
      baseBrier = baseline.brier;
      newBrier = candidate.brier;
      baseLog = baseline.logLoss;
      newLog = candidate.logLoss;
      early = first.meanGain;
      recent = second.meanGain;
      status = baseBrier - newBrier >= minimumGain &&
          early >= minimumHalfGain && recent >= minimumHalfGain &&
          newLog <= baseLog
        ? BrainLearningStatus.eligibleForShadowTrial
        : BrainLearningStatus.rejected;
    }
    return BrainLearningReport(engine: engine, modelVersion: modelVersion,
      parameterVersion: parameterVersion, country: country, league: league,
      market: m, trainingCutoff: trainingCutoff, evaluatedAt: asOf,
      trainingSamples: train.length, trainingDays: trainingDays,
      validationSamples: test.length, validationDays: validationDays,
      status: status, trainingResidual: residual, candidateShift: shift,
      baselineBrier: baseBrier, candidateBrier: newBrier,
      baselineLogLoss: baseLog, candidateLogLoss: newLog,
      earlyGain: early, recentGain: recent);
  }

  static int _days(List<BrainExperience> rows) => rows.map((e) =>
    e.forecast.kickoff.toUtc().toIso8601String().substring(0, 10)).toSet().length;

  static bool _same(BrainExperience a, BrainExperience b) =>
    a.forecast.kickoff == b.forecast.kickoff &&
    a.forecast.recordedAt == b.forecast.recordedAt &&
    a.forecast.inputsKnownAt == b.forecast.inputsKnownAt &&
    a.forecast.probability == b.forecast.probability &&
    a.outcome.homeGoals == b.outcome.homeGoals &&
    a.outcome.awayGoals == b.outcome.awayGoals &&
    a.outcome.knownAt == b.outcome.knownAt && a.occurred == b.occurred;
}

class _Scores {
  int n = 0;
  double square = 0, log = 0, gain = 0;
  void add(double p, bool occurred) {
    final d = p - (occurred ? 1.0 : 0.0);
    square += d * d;
    final safe = p.clamp(1e-12, 1 - 1e-12).toDouble();
    log -= math.log(occurred ? safe : 1 - safe);
    n++;
  }
  void addGain(double value) {
    gain += value;
    n++;
  }
  double get brier => square / n;
  double get logLoss => log / n;
  double get meanGain => gain / n;
}
