import 'goalvdline_quote_policy.dart';
import 'goalvdline_quoted_archive.dart';
import 'smartbet_analysis_market_settlement.dart';
import 'smartbet_analysis_history_store.dart';

enum GoalVdLinePriceBand {
  missing('Senza quota'),
  low('Fino a 1,20'),
  first('Oltre 1,20 e sotto 1,30'),
  middle('Da 1,30 a meno di 1,50'),
  high('Da 1,50 a meno di 2,00'),
  long('Da 2,00');

  const GoalVdLinePriceBand(this.label);
  final String label;

  static GoalVdLinePriceBand of(double? odd) {
    if (odd == null || !odd.isFinite || odd <= 1) return missing;
    if (!GoalVdLineQuotePolicy.isPlayable(odd)) return low;
    if (odd < 1.30) return first;
    if (odd < 1.50) return middle;
    if (odd < 2) return high;
    return long;
  }
}

/// One observation per engine, fixture and market. Never count the
/// simulator/ensemble's mutually exclusive research outcomes as picks.
class GoalVdLinePredictionQuality {
  final List<SmartBetAnalysisRecord> verified;
  final List<SmartBetAnalysisRecord> priced;

  GoalVdLinePredictionQuality._(this.verified, this.priced);

  static bool namedEngine(SmartBetAnalysisRecord row) =>
      row.engine == SmartBetAnalysisEngine.smartBet ||
      row.engine == SmartBetAnalysisEngine.diego;

  static bool hasPrice(SmartBetAnalysisRecord row) =>
      namedEngine(row) &&
      row.qualified != false &&
      GoalVdLineQuotePolicy.isPlayable(row.quotedOdd);

  static bool resolvedBy(SmartBetAnalysisRecord row, DateTime cutoff) {
    final known = row.outcomeKnownBy;
    return row.prospectiveEligible &&
        row.fixtureId > 0 &&
        row.firstSeenAt.isBefore(row.matchDate) &&
        known != null &&
        known.isAfter(row.matchDate) &&
        !known.isAfter(cutoff) &&
        (row.actualHomeGoals ?? -1) >= 0 &&
        (row.actualAwayGoals ?? -1) >= 0 &&
        (row.status == SmartBetAnalysisStatus.correct ||
            row.status == SmartBetAnalysisStatus.wrong);
  }

  factory GoalVdLinePredictionQuality.fromHistory(
    Iterable<SmartBetAnalysisRecord> history, {
    required DateTime asOf,
  }) {
    final first = <String, SmartBetAnalysisRecord>{};
    for (final row in history) {
      if (!namedEngine(row) || !resolvedBy(row, asOf)) continue;
      final previous = first[row.key];
      if (previous == null || row.firstSeenAt.isBefore(previous.firstSeenAt)) {
        first[row.key] = row;
      }
    }
    final rows = first.values.toList(growable: false);
    return GoalVdLinePredictionQuality._(
      rows,
      rows.where(hasPrice).toList(growable: false),
    );
  }
}

class GoalVdLineAccuracy {
  int count = 0, hits = 0, measured = 0, _measuredHits = 0;
  double _sum = 0, _squaredError = 0;
  double? get hitRate => count == 0 ? null : hits / count;
  double? get expected => measured == 0 ? null : _sum / measured;
  double? get observed => measured == 0 ? null : _measuredHits / measured;
  double? get brier => measured == 0 ? null : _squaredError / measured;

  void add({required bool correct, required double? probability}) {
    count++;
    if (correct) hits++;
    if (probability == null ||
        !probability.isFinite ||
        probability < 0 ||
        probability > 1) {
      return;
    }
    measured++;
    if (correct) _measuredHits++;
    _sum += probability;
    final error = probability - (correct ? 1 : 0);
    _squaredError += error * error;
  }

  GoalVdLineAccuracy();
  GoalVdLineAccuracy.fromRows(Iterable<SmartBetAnalysisRecord> rows) {
    for (final row in rows) {
      add(
        correct: row.status == SmartBetAnalysisStatus.correct,
        probability: row.probability,
      );
    }
  }
}

/// Re-settle the selected market against the same game's verified score.
/// Never copy the hit/miss label from a different event on the fixture.
class GoalVdLineQuotedResults {
  static Map<SmartBetAnalysisEngine, GoalVdLineAccuracy> evaluate({
    required Iterable<GoalVdLineQuotedPick> picks,
    required Iterable<SmartBetAnalysisRecord> history,
    required DateTime asOf,
  }) {
    final results = <SmartBetAnalysisEngine, GoalVdLineAccuracy>{
      for (final e in SmartBetAnalysisEngine.values) e: GoalVdLineAccuracy(),
    };
    final scores = <(int, int), (int, int)>{};
    final conflicts = <(int, int)>{};
    for (final row in history) {
      if (!GoalVdLinePredictionQuality.resolvedBy(row, asOf)) continue;
      final key = (row.fixtureId, row.matchDate.microsecondsSinceEpoch);
      final score = (row.actualHomeGoals!, row.actualAwayGoals!);
      if (scores.putIfAbsent(key, () => score) != score) conflicts.add(key);
    }
    final seen = <String>{};
    for (final p in picks) {
      final key = (p.fixtureId, p.kickoff.microsecondsSinceEpoch);
      final score = scores[key];
      if (!p.valid ||
          score == null ||
          conflicts.contains(key) ||
          !seen.add(p.key)) {
        continue;
      }
      final engine = SmartBetAnalysisEngine.values
          .where((e) => e.name == p.engine)
          .firstOrNull;
      if (engine == null) continue;
      final outcome = SmartBetAnalysisMarketSettlement.evaluate(
        market: p.market,
        homeGoals: score.$1,
        awayGoals: score.$2,
      );
      if (outcome == SmartBetAnalysisSettlement.unsupported) continue;
      results[engine]!.add(
        correct: outcome == SmartBetAnalysisSettlement.correct,
        probability: p.probability,
      );
    }
    return results;
  }
}
