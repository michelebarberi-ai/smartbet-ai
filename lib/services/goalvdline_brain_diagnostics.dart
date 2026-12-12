import '../ai/confidence_engine.dart';
import '../ai/risk_engine.dart';
import '../ai/explanation_engine.dart';
import 'goalvdline_brain_memory.dart';
import 'goalvdline_individual_learning.dart';

class BrainDiagnosticReport {
  final BrainForecast forecast;
  final ForecastEvidence evidence;
  final ForecastRiskReview risk;
  final List<String> explanations;
  const BrainDiagnosticReport(this.forecast, this.evidence,
    this.risk, this.explanations);
  bool get allowedForLiveSelection => false;
}

/// Research read path connecting the individual ledger to the new diagnostics.
/// No prices, mutations, network requests or live decision output.
class GoalVdLineBrainDiagnostics {
  const GoalVdLineBrainDiagnostics();

  Future<BrainDiagnosticReport> review(BrainForecast forecast, {
    required DateTime trainingCutoff, required DateTime asOf,
    Iterable<BrainForecast> comparison = const [],
  }) async {
    if (forecast.recordedAt.isAfter(asOf) || !asOf.isBefore(forecast.kickoff)) {
      throw ArgumentError('Not a valid pre-match review');
    }
    final history = await const GoalVdLineIndividualLearning().reviewMemory(
      engine: forecast.engine, modelVersion: forecast.modelVersion,
      parameterVersion: forecast.parameterVersion, country: forecast.country,
      league: forecast.league, market: forecast.market,
      trainingCutoff: trainingCutoff, asOf: forecast.recordedAt);
    final evidence = ConfidenceEngine.assess(forecast, asOf: asOf,
      history: history);
    final risk = const RiskEngine().assess(forecast, evidence,
      comparison: comparison, asOf: asOf);
    return BrainDiagnosticReport(forecast, evidence, risk,
      const ExplanationEngine().explain(forecast, evidence, risk));
  }
}
