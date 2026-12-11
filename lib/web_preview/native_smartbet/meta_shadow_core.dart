import '../../models/analysis_result.dart';

// W30B: B91 source extraction, no-history shadow branch only.
// No persistence, expanded native comparison, or historical weighting.
/// B67: a *dependent ensemble*, not a fourth independent AI model.
/// None of these diagnostics are betting instructions or calibrated odds.
enum GoalVdLineFourthBrainStatus {
  insufficientSources,
  exploratoryShadow,
  historicalShadow,
  divergentShadow,
}

class GoalVdLineFourthBrainForecast {
  final String market;
  final double probability;
  final double smartBetProbability;
  final double diegoProbability;
  final double? simulatorProbability;
  final String? simulatorInputSource;

  /// Combined weights sum to 1; the simulator uses its parent's budget.
  final double smartBetWeight;
  final double diegoWeight;
  final double simulatorWeight;
  final double disagreementPoints;
  final bool evidenceQualified;
  final GoalVdLineFourthBrainStatus status;

  const GoalVdLineFourthBrainForecast({
    required this.market,
    required this.probability,
    required this.smartBetProbability,
    required this.diegoProbability,
    required this.simulatorProbability,
    required this.simulatorInputSource,
    required this.smartBetWeight,
    required this.diegoWeight,
    required this.simulatorWeight,
    required this.disagreementPoints,
    required this.evidenceQualified,
    required this.status,
  });

  /// The fourth brain NEVER authorizes a live coupon.
  bool get allowedForLiveSelection => false;
}

class GoalVdLineFourthBrainReport {
  final int fixtureId;
  final DateTime evaluatedAt;
  final List<GoalVdLineFourthBrainForecast> forecasts;

  const GoalVdLineFourthBrainReport({
    required this.fixtureId,
    required this.evaluatedAt,
    required this.forecasts,
  });
}

/// Pure market-by-market synthesis. Requires both independently sourced
/// SmartBet and Diego forecasts for precisely the SAME full-time market.
/// Simulator is a dependent sensitivity estimate, never a third vote.
class GoalVdLineFourthBrainService {
  const GoalVdLineFourthBrainService();

  static const markets = <String>[
    '1', 'X', '2', 'GOAL', 'NO GOAL', 'OVER 2.5', 'UNDER 2.5',
  ];

  // The added markets share exactly the same event definitions and
  // can be settled from the verified full-time score.
  static const expandedMarkets = <String>[
    ...markets, '1X', 'X2', '12', 'OVER 1.5', 'UNDER 1.5',
  ];

  static void _addDoubleChance(Map<String, double> result, List<double> triple) {
    if (!_fullDistribution(triple)) return;
    final sum = triple.reduce((a, b) => a + b);
    result.addAll({
      '1X': (triple[0] + triple[1]) / sum,
      'X2': (triple[1] + triple[2]) / sum,
      '12': (triple[0] + triple[2]) / sum,
    });
  }

  static const double _simulatorFractionOfParent = 0.25;
  static const double _divergenceThreshold = 0.20;
  static const String modelVersion = 'META_B67_V1';

  static bool _valid(double? p) =>
      p != null && p.isFinite && p >= 0 && p <= 1;

  static bool _fullDistribution(List<double> numbers) =>
      numbers.every(_valid) &&
      numbers.reduce((a, b) => a + b) >= 0.98 &&
      numbers.reduce((a, b) => a + b) <= 1.02;

  /// No value is manufactured when a data family is absent or contradictory.
  static Map<String, double> smartBetMarkets(AnalysisResult analysis, {bool expanded = false}) {
    if (analysis.smartScore <= 0) return const {};
    final result = <String, double>{};
    final triple = [
      analysis.homeProbability / 100.0,
      analysis.drawProbability / 100.0,
      analysis.awayProbability / 100.0,
    ];
    if (_fullDistribution(triple)) {
      result.addAll({'1': triple[0], 'X': triple[1], '2': triple[2]});
    }
    final goal = [analysis.goalProbability / 100.0,
      analysis.noGoalProbability / 100.0];
    if (_fullDistribution(goal)) {
      result.addAll({'GOAL': goal[0], 'NO GOAL': goal[1]});
    }
    final totals = [analysis.over25Probability / 100.0,
      analysis.under25Probability / 100.0];
    if (_fullDistribution(totals)) {
      result.addAll({'OVER 2.5': totals[0], 'UNDER 2.5': totals[1]});
    }
    if (expanded) {
      _addDoubleChance(result, triple);
      final totals15 = [analysis.over15Probability / 100.0,
        analysis.under15Probability / 100.0];
      if (_fullDistribution(totals15)) {
        result.addAll({'OVER 1.5': totals15[0], 'UNDER 1.5': totals15[1]});
      }
    }
    return result;
  }

  GoalVdLineFourthBrainReport evaluate({
    required int fixtureId,
    required String country,
    required String league,
    required DateTime kickoffAt,
    required DateTime asOf,
    required Map<String, double> smartBet,
    required Map<String, double> diego,
    Map<String, double> simulator = const {},
    String? simulatorInputSource,
    bool expanded = false,
  }) {
    final clock = asOf.toUtc();
    final kickoff = kickoffAt.toUtc();
    if (fixtureId <= 0 || !clock.isBefore(kickoff) ||
        country.trim().isEmpty || league.trim().isEmpty) {
      return GoalVdLineFourthBrainReport(
        fixtureId: fixtureId, evaluatedAt: clock, forecasts: const [],
      );
    }

    final results = <GoalVdLineFourthBrainForecast>[];
    for (final market in expanded ? expandedMarkets : markets) {
      final smartP = smartBet[market], diegoP = diego[market];
      if (!_valid(smartP) || !_valid(diegoP)) continue;

      // Original no-history branch; historical weights are unavailable.
      const double smartParentWeight = 0.5;
      const qualified = false;

      final diegoParentWeight = 1.0 - smartParentWeight;
      final parent = simulatorInputSource;
      final simP = simulator[market];
      final hasSimulator = _valid(simP) &&
          (parent == 'smartBet' || parent == 'diego');

      final double simulatorWeight;
      final double smartWeight;
      final double diegoWeight;
      if (hasSimulator && parent == 'smartBet') {
        simulatorWeight = smartParentWeight * _simulatorFractionOfParent;
        smartWeight = smartParentWeight - simulatorWeight;
        diegoWeight = diegoParentWeight;
      } else if (hasSimulator && parent == 'diego') {
        simulatorWeight = diegoParentWeight * _simulatorFractionOfParent;
        smartWeight = smartParentWeight;
        diegoWeight = diegoParentWeight - simulatorWeight;
      } else {
        simulatorWeight = 0;
        smartWeight = smartParentWeight;
        diegoWeight = diegoParentWeight;
      }

      final p = (smartP! * smartWeight +
          diegoP! * diegoWeight +
          (hasSimulator ? simP! * simulatorWeight : 0))
          .clamp(0.0, 1.0).toDouble();
      final gap = (smartP - diegoP).abs();
      final status = gap >= _divergenceThreshold
          ? GoalVdLineFourthBrainStatus.divergentShadow
          : qualified
              ? GoalVdLineFourthBrainStatus.historicalShadow
              : GoalVdLineFourthBrainStatus.exploratoryShadow;

      results.add(GoalVdLineFourthBrainForecast(
        market: market,
        probability: p,
        smartBetProbability: smartP,
        diegoProbability: diegoP,
        simulatorProbability: hasSimulator ? simP : null,
        simulatorInputSource: hasSimulator ? parent : null,
        smartBetWeight: smartWeight,
        diegoWeight: diegoWeight,
        simulatorWeight: simulatorWeight,
        disagreementPoints: gap * 100,
        evidenceQualified: qualified,
        status: status,
      ));
    }

    results.sort((a, b) {
      final byP = b.probability.compareTo(a.probability);
      return byP != 0 ? byP : a.market.compareTo(b.market);
    });
    return GoalVdLineFourthBrainReport(
      fixtureId: fixtureId,
      evaluatedAt: clock,
      forecasts: List.unmodifiable(results),
    );
  }

}
