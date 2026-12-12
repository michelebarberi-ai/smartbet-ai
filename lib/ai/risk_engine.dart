import '../services/goalvdline_brain_memory.dart';
import 'confidence_engine.dart';

enum ForecastRiskFlag { missingValidation, incompatibleValidation, divergence,
  incompleteComparison }

class ForecastRiskReview {
  final double nonOccurrenceProbability;
  final double? disagreement;
  final Set<ForecastRiskFlag> flags;
  const ForecastRiskReview({
    required this.nonOccurrenceProbability, required this.disagreement,
    required this.flags,
  });
  // This is an evidence warning, not a prediction interval or stake rating.
  bool get requiresReview => flags.isNotEmpty;
}

class RiskEngine {
  const RiskEngine();
  static const divergenceThreshold = .20;

  ForecastRiskReview assess(BrainForecast forecast, ForecastEvidence evidence, {
    Iterable<BrainForecast> comparison = const [],
    required DateTime asOf,
  }) {
    if (forecast.recordedAt.isAfter(asOf) || !asOf.isBefore(forecast.kickoff)) {
      throw ArgumentError('Not a valid pre-match review');
    }
    final flags = <ForecastRiskFlag>{};
    if (evidence.status == EvidenceStatus.insufficient) {
      flags.add(ForecastRiskFlag.missingValidation);
    }
    if (evidence.status == EvidenceStatus.incompatible) {
      flags.add(ForecastRiskFlag.incompatibleValidation);
    }
    final values = <double>[forecast.probability];
    final seen = {forecast.engine};
    for (final other in comparison) {
      if (other.fixtureId != forecast.fixtureId ||
          other.kickoff != forecast.kickoff ||
          other.country != forecast.country || other.league != forecast.league ||
          other.market != forecast.market || other.recordedAt.isAfter(asOf) ||
          !seen.add(other.engine)) {
        flags.add(ForecastRiskFlag.incompleteComparison);
        continue;
      }
      values.add(other.probability);
    }
    // A spread is descriptive; agreement does not establish independence.
    double? gap;
    if (values.length > 1) {
      values.sort();
      gap = values.last - values.first;
      if (gap + 1e-12 >= divergenceThreshold) {
        flags.add(ForecastRiskFlag.divergence);
      }
    } else {
      flags.add(ForecastRiskFlag.incompleteComparison);
    }
    return ForecastRiskReview(
      nonOccurrenceProbability: 1 - forecast.probability,
      disagreement: gap, flags: Set.unmodifiable(flags));
  }
}
