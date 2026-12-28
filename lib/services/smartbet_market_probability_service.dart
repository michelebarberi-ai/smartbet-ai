import '../models/analysis_result.dart';
import 'goalvdline_score_distribution.dart';

/// Probabilità dei mercati estesi SmartBet.
///
/// Le combo vengono calcolate sulla distribuzione congiunta dei punteggi:
/// non moltiplichiamo probabilità marginali correlate.
class SmartBetMarketProbabilityService {
  const SmartBetMarketProbabilityService._();

  /// Mercati OR: e' sufficiente che si verifichi almeno una condizione.
  /// NON sono combo AND (contrassegnate con '+').
  /// Una stima modello OR non implica una quota offerta dal bookmaker.
  static const List<String> orMarkets = <String>[
    'GOAL O OVER 1.5',
    'GOAL O OVER 2.5',
    '1X O OVER 1.5',
    '1X O OVER 2.5',
    'X O OVER 1.5',
    'X O OVER 2.5',
    '1 O OVER 1.5',
    '1 O OVER 2.5',
    'X O UNDER 2.5',
    'X O UNDER 3.5',
    '2 O UNDER 2.5',
    '2 O UNDER 3.5',
    '1X O UNDER 2.5',
    '1X O UNDER 3.5',
  ];

  static const List<String> extendedMarkets = <String>[
    ...orMarkets,
    'OVER 3.5',
    'UNDER 3.5',
    'OVER 4.5',
    'UNDER 4.5',
    'CASA SEGNA',
    'OSPITE SEGNA',
    'CASA SEGNA PRIMA',
    'OSPITE SEGNA PRIMA',
    'CASA 2+ GOL',
    'OSPITE 2+ GOL',
    'CASA 3+ GOL',
    'OSPITE 3+ GOL',
    'GOAL + O2.5',
    'NO GOAL + U2.5',
    'MULTIGOL 1-4',
    'MULTIGOL 2-4',
    'MULTIGOL 2-5',
    'MULTIGOL 3-5',
    '1X + O1.5',
    'X2 + O1.5',
    '1X + U3.5',
    'X2 + U3.5',
    '1 + O1.5',
    '2 + O1.5',
    '1 + U3.5',
    '2 + U3.5',
    '1X + O2.5',
    'X2 + O2.5',
    '1X + U2.5',
    'X2 + U2.5',
  ];

  // The result is immutable. Reuse its fitted grid across the many
  // selectors on one screen, without retaining old matches permanently.
  static final _cache = Expando<_FittedMarkets>();

  static int probabilityFor(AnalysisResult result, String market) =>
      estimateFor(result, market) ?? 0;

  /// A failed fit is unavailable, never evidence of a zero probability.
  static int? estimateFor(AnalysisResult result, String market) {
    final key = market.trim().toUpperCase();
    if (!extendedMarkets.contains(key)) return null;
    final fitted = _cache[result] ??= _FittedMarkets(
      GoalVdLineScoreDistribution.fit(result),
    );
    if (fitted.scores.isEmpty) return null;
    return fitted.values.putIfAbsent(key, () => _estimate(fitted.scores, key));
  }

  static int _estimate(List<GoalVdLineScore> scores, String key) {
    // Conditional on a score, the first goal is assigned proportionally
    // under the same constant-rate assumption as the original Poisson model.
    if (key == 'CASA SEGNA PRIMA' || key == 'OSPITE SEGNA PRIMA') {
      double p = 0;
      for (final s in scores) {
        final goals = s.home + s.away;
        if (goals > 0) {
          p +=
              s.probability *
              (key == 'CASA SEGNA PRIMA' ? s.home : s.away) /
              goals;
        }
      }
      return (100 * p).round().clamp(0, 100);
    }

    bool accepts(int home, int away) {
      final total = home + away;

      switch (key) {
        case 'GOAL O OVER 1.5':
          return (home >= 1 && away >= 1) || total >= 2;
        case 'GOAL O OVER 2.5':
          return (home >= 1 && away >= 1) || total >= 3;
        case '1X O OVER 1.5':
          return home >= away || total >= 2;
        case '1X O OVER 2.5':
          return home >= away || total >= 3;
        case 'X O OVER 1.5':
          return home == away || total >= 2;
        case 'X O OVER 2.5':
          return home == away || total >= 3;
        case '1 O OVER 1.5':
          return home > away || total >= 2;
        case '1 O OVER 2.5':
          return home > away || total >= 3;
        case 'X O UNDER 2.5':
          return home == away || total <= 2;
        case 'X O UNDER 3.5':
          return home == away || total <= 3;
        case '2 O UNDER 2.5':
          return away > home || total <= 2;
        case '2 O UNDER 3.5':
          return away > home || total <= 3;
        case '1X O UNDER 2.5':
          return home >= away || total <= 2;
        case '1X O UNDER 3.5':
          return home >= away || total <= 3;
        case 'OVER 3.5':
          return total >= 4;
        case 'UNDER 3.5':
          return total <= 3;
        case 'OVER 4.5':
          return total >= 5;
        case 'UNDER 4.5':
          return total <= 4;
        case 'CASA SEGNA':
          return home >= 1;
        case 'OSPITE SEGNA':
          return away >= 1;
        case 'CASA 2+ GOL':
          return home >= 2;
        case 'OSPITE 2+ GOL':
          return away >= 2;
        case 'CASA 3+ GOL':
          return home >= 3;
        case 'OSPITE 3+ GOL':
          return away >= 3;
        case 'MULTIGOL 1-4':
          return total >= 1 && total <= 4;
        case 'MULTIGOL 2-4':
          return total >= 2 && total <= 4;
        case 'MULTIGOL 2-5':
          return total >= 2 && total <= 5;
        case 'MULTIGOL 3-5':
          return total >= 3 && total <= 5;
        case '1X + O1.5':
          return home >= away && total >= 2;
        case 'X2 + O1.5':
          return away >= home && total >= 2;
        case '1X + U3.5':
          return home >= away && total <= 3;
        case 'X2 + U3.5':
          return away >= home && total <= 3;
        case '1 + O1.5':
          return home > away && total >= 2;
        case '2 + O1.5':
          return away > home && total >= 2;
        case '1 + U3.5':
          return home > away && total <= 3;
        case '2 + U3.5':
          return away > home && total <= 3;
        case '1X + O2.5':
          return home >= away && total >= 3;
        case 'X2 + O2.5':
          return away >= home && total >= 3;
        case '1X + U2.5':
          return home >= away && total <= 2;
        case 'X2 + U2.5':
          return away >= home && total <= 2;
        case 'GOAL + O2.5':
          return home >= 1 && away >= 1 && total >= 3;
        case 'NO GOAL + U2.5':
          return (home == 0 || away == 0) && total <= 2;
        default:
          return false;
      }
    }

    var totalMass = 0.0;
    var acceptedMass = 0.0;

    for (final score in scores) {
      totalMass += score.probability;

      if (accepts(score.home, score.away)) {
        acceptedMass += score.probability;
      }
    }

    if (totalMass <= 0) {
      return 0;
    }

    return ((acceptedMass / totalMass) * 100).round().clamp(0, 100);
  }
}

class _FittedMarkets {
  final List<GoalVdLineScore> scores;
  final values = <String, int>{};
  _FittedMarkets(this.scores);
}
