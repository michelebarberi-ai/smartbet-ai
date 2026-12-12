import '../models/match_model.dart';
import '../services/goalvdline_brain_memory.dart';
import '../services/goalvdline_individual_learning.dart';

enum EvidenceStatus { insufficient, measured, incompatible }

class ForecastEvidence {
  final EvidenceStatus status;
  final int? sampleSize, distinctDays;
  final double? brier, logLoss;
  const ForecastEvidence(this.status, {
    this.sampleSize, this.distinctDays, this.brier, this.logLoss,
  });
}

class ConfidenceEngine {
  // Existing B91 API; preserve behavior for all legacy call sites.
  static int calculate(MatchModel match) {
    int score = match.smartScore;
    if (score > 100) score = 100;
    if (score < 0) score = 0;
    return score;
  }

  /// Describe measured performance, not a made-up confidence percentage.
  /// Only the exact engine/version/segment and completed historical evaluation
  /// are comparable. The candidate shift is deliberately not applied.
  static ForecastEvidence assess(BrainForecast forecast, {
    required DateTime asOf, BrainLearningReport? history,
  }) {
    if (history == null) {
      return const ForecastEvidence(EvidenceStatus.insufficient);
    }
    if (history.engine != forecast.engine ||
        history.modelVersion != forecast.modelVersion ||
        history.parameterVersion != forecast.parameterVersion ||
        history.country != forecast.country || history.league != forecast.league ||
        history.market != forecast.market ||
        !history.trainingCutoff.isBefore(history.evaluatedAt) ||
        history.evaluatedAt.isAfter(forecast.recordedAt) ||
        forecast.recordedAt.isAfter(asOf) ||
        !asOf.isBefore(forecast.kickoff)) {
      return const ForecastEvidence(EvidenceStatus.incompatible);
    }
    final brier = history.baselineBrier, loss = history.baselineLogLoss;
    if (history.status == BrainLearningStatus.insufficientData ||
        history.trainingSamples < GoalVdLineIndividualLearning.minimumTraining ||
        history.trainingDays < GoalVdLineIndividualLearning.minimumTrainingDays ||
        history.validationSamples < GoalVdLineIndividualLearning.minimumValidation ||
        history.validationDays < GoalVdLineIndividualLearning.minimumValidationDays ||
        brier == null || !brier.isFinite || brier < 0 || brier > 1 ||
        loss == null || !loss.isFinite || loss < 0) {
      return ForecastEvidence(EvidenceStatus.insufficient,
        sampleSize: history.validationSamples, distinctDays: history.validationDays);
    }
    return ForecastEvidence(EvidenceStatus.measured,
      sampleSize: history.validationSamples, distinctDays: history.validationDays,
      brier: brier, logLoss: loss);
  }
}
