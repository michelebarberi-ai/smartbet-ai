import 'dart:math' as math;

import 'goalvdline_brain_memory.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

enum MetaReviewStatus {
  insufficientSources, insufficientHistory, divergent, correlated, research,
}

class MetaJudgment {
  final MetaReviewStatus status;
  final int pairedFixtures, distinctDays;
  final double? exploratoryProbability;
  final double? disagreement;
  final Map<SmartBetAnalysisEngine, double> weights, historicalBrier;
  final Map<String, double> residualCorrelations;
  const MetaJudgment({
    required this.status, required this.pairedFixtures, required this.distinctDays,
    required this.exploratoryProbability, required this.disagreement,
    required this.weights, required this.historicalBrier,
    required this.residualCorrelations,
  });

  // No candidate may be promoted by this research service.
  bool get allowedForLiveSelection => false;
  bool get abstains => status != MetaReviewStatus.research;
}

/// Own decision policy; not a fourth independent sporting forecast.
/// Accepts only versioned native forecasts with adapter-attested provenance.
/// Historical error correlations are descriptive, not proof of independence.
class GoalVdLineMetaCandidate {
  const GoalVdLineMetaCandidate();
  static const modelVersion = 'B92_META_REVIEW_V1';
  static const parameterVersion = 'research_v1';
  static const minimumPairedFixtures = 100;
  static const minimumDays = 30;
  static const divergenceThreshold = .20;
  static const correlationThreshold = .85;
  static const engines = [
    SmartBetAnalysisEngine.smartBet, SmartBetAnalysisEngine.diego,
    SmartBetAnalysisEngine.simulator,
  ];

  MetaJudgment evaluate({
    required List<BrainForecast> forecasts,
    required Iterable<BrainExperience> history,
    required DateTime asOf,
    required bool autonomousSimulator,
  }) {
    const insufficient = MetaJudgment(
      status: MetaReviewStatus.insufficientSources, pairedFixtures: 0,
      distinctDays: 0, exploratoryProbability: null, disagreement: null,
      weights: {}, historicalBrier: {}, residualCorrelations: {},
    );
    // The adapter must positively establish autonomous simulator provenance.
    if (!autonomousSimulator || forecasts.length != engines.length) {
      return insufficient;
    }
    final current = {for (final f in forecasts) f.engine: f};
    if (!engines.every(current.containsKey)) return insufficient;
    final target = current[engines.first]!;
    if (!asOf.isBefore(target.kickoff) || forecasts.any((f) =>
        f.fixtureId != target.fixtureId || f.market != target.market ||
        f.country != target.country || f.league != target.league ||
        f.kickoff != target.kickoff || f.recordedAt.isAfter(asOf))) {
      return insufficient;
    }

    final rows = <int, Map<SmartBetAnalysisEngine, BrainExperience>>{};
    final conflicts = <int>{};
    for (final e in history) {
      final f = e.forecast, o = e.outcome;
      final version = current[f.engine];
      if (version == null || f.fixtureId == target.fixtureId ||
          f.market != target.market || f.country != target.country ||
          f.league != target.league || f.modelVersion != version.modelVersion ||
          f.parameterVersion != version.parameterVersion ||
          o.fixtureId != f.fixtureId || o.kickoff != f.kickoff ||
          !o.knownAt.isBefore(asOf)) continue;
      final settlement = SmartBetAnalysisMarketSettlement.evaluate(
        market: f.market, homeGoals: o.homeGoals, awayGoals: o.awayGoals,
      );
      if (settlement == SmartBetAnalysisSettlement.unsupported ||
          (settlement == SmartBetAnalysisSettlement.correct) != e.occurred) {
        conflicts.add(f.fixtureId);
        continue;
      }
      final group = rows.putIfAbsent(f.fixtureId, () => {});
      final previous = group[f.engine];
      if (previous != null) {
        if (previous.forecast.probability != f.probability ||
            previous.forecast.recordedAt != f.recordedAt ||
            previous.forecast.kickoff != f.kickoff ||
            previous.outcome.homeGoals != o.homeGoals ||
            previous.outcome.awayGoals != o.awayGoals ||
            previous.outcome.knownAt != o.knownAt) {
          conflicts.add(f.fixtureId);
        }
        continue;
      }
      group[f.engine] = e;
    }
    final paired = rows.entries.where((entry) {
      if (conflicts.contains(entry.key) ||
          !engines.every(entry.value.containsKey)) return false;
      final first = entry.value[engines.first]!;
      return entry.value.values.every((e) =>
        e.forecast.kickoff == first.forecast.kickoff &&
        e.outcome.homeGoals == first.outcome.homeGoals &&
        e.outcome.awayGoals == first.outcome.awayGoals &&
        e.occurred == first.occurred);
    }).map((e) => e.value).toList();
    final days = paired.map((r) =>
      r[engines.first]!.forecast.kickoff.toUtc().toIso8601String()
        .substring(0, 10)).toSet().length;
    final ps = engines.map((e) => current[e]!.probability).toList();
    final gap = ps.reduce(math.max) - ps.reduce(math.min);
    final enough = paired.length >= minimumPairedFixtures && days >= minimumDays;
    final brier = <SmartBetAnalysisEngine, double>{};
    final correlations = <String, double>{};
    final weights = <SmartBetAnalysisEngine, double>{
      for (final e in engines) e: 1 / engines.length,
    };

    if (enough) {
      final residuals = <SmartBetAnalysisEngine, List<double>>{
        for (final e in engines) e: paired.map((r) => r[e]!.residual).toList(),
      };
      for (final e in engines) {
        brier[e] = paired.fold<double>(0, (s, r) => s + r[e]!.brier)
          / paired.length;
      }
      for (var i = 0; i < engines.length; i++) {
        for (var j = i + 1; j < engines.length; j++) {
          final a = engines[i], b = engines[j];
          final value = _correlation(residuals[a]!, residuals[b]!);
          if (value != null) correlations['${a.name}|${b.name}'] = value;
        }
      }
      // Regularized inverse Brier. A highly correlated pair is penalized
      // rather than counted as two full votes. No unlimited weight concentration.
      final raw = <SmartBetAnalysisEngine, double>{};
      for (final e in engines) {
        var related = 0;
        for (final pair in correlations.entries) {
          if (pair.key.split('|').contains(e.name) &&
              pair.value >= correlationThreshold) {
            related++;
          }
        }
        raw[e] = 1 / ((.10 + brier[e]!) * (1 + related * .5));
      }
      final sum = raw.values.fold<double>(0, (s, v) => s + v);
      for (final e in engines) {
        weights[e] = .5 / engines.length + .5 * raw[e]! / sum;
      }
    }

    final strongCorrelation = correlations.values.any((r) =>
      r >= correlationThreshold);
    final status = gap + 1e-12 >= divergenceThreshold
        ? MetaReviewStatus.divergent
        : !enough ? MetaReviewStatus.insufficientHistory
        : strongCorrelation || correlations.length != 3
          ? MetaReviewStatus.correlated : MetaReviewStatus.research;
    final p = engines.fold<double>(0, (s, e) =>
      s + weights[e]! * current[e]!.probability);
    return MetaJudgment(status: status, pairedFixtures: paired.length,
      distinctDays: days, exploratoryProbability: p.clamp(0, 1).toDouble(),
      disagreement: gap, weights: Map.unmodifiable(weights),
      historicalBrier: Map.unmodifiable(brier),
      residualCorrelations: Map.unmodifiable(correlations));
  }

  static double? _correlation(List<double> a, List<double> b) {
    final ma = a.fold<double>(0, (s, v) => s + v) / a.length;
    final mb = b.fold<double>(0, (s, v) => s + v) / b.length;
    double va = 0, vb = 0, cross = 0;
    for (var i = 0; i < a.length; i++) {
      final da = a[i] - ma, db = b[i] - mb;
      va += da * da; vb += db * db; cross += da * db;
    }
    if (va <= 1e-12 || vb <= 1e-12) return null;
    return (cross / math.sqrt(va * vb)).clamp(-1, 1).toDouble();
  }
}
