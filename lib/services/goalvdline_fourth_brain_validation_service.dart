import 'goalvdline_rome_day_window.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

/// Historical, strictly paired audit: identical fixture/country/league/market,
/// verified final score and prospective prediction from each parent and meta.
/// A lower Brier is not proof of future superiority or permission for live use.
class GoalVdLineFourthBrainValidationReport {
  final int completeTriplets;
  final int distinctFixtures;
  final int distinctMatchDays;
  final int rejected;
  final int conflicts;
  final double? smartBetBrier;
  final double? diegoBrier;
  final double? metaBrier;

  const GoalVdLineFourthBrainValidationReport({
    required this.completeTriplets,
    required this.distinctFixtures,
    required this.distinctMatchDays,
    required this.rejected,
    required this.conflicts,
    required this.smartBetBrier,
    required this.diegoBrier,
    required this.metaBrier,
  });

  bool get exploratorySample => distinctFixtures >= 30 &&
      distinctMatchDays >= 10;
  bool get researchSample => distinctFixtures >= 100 &&
      distinctMatchDays >= 14;

  /// Positive = Meta AI Brier is below BOTH parents on the paired sample.
  /// Descriptive only; cannot authorize deployment.
  double? get marginBelowBestParent {
    if (smartBetBrier == null || diegoBrier == null || metaBrier == null) {
      return null;
    }
    final best = smartBetBrier! < diegoBrier!
        ? smartBetBrier! : diegoBrier!;
    return best - metaBrier!;
  }
}

class GoalVdLineFourthBrainValidationService {
  const GoalVdLineFourthBrainValidationService();

  GoalVdLineFourthBrainValidationReport evaluate({
    required Iterable<SmartBetAnalysisRecord> history,
    required DateTime asOf,
  }) {
    final cutoff = asOf.toUtc();
    final grouped =
        <String, Map<SmartBetAnalysisEngine, SmartBetAnalysisRecord>>{};
    final conflicts = <String>{};
    var rejected = 0;

    for (final record in history) {
      // The mathematical simulator itself is NOT independent.
      if (record.engine == SmartBetAnalysisEngine.simulator) continue;

      final market = normalizeAnalysisMarket(record.market);
      final known = record.outcomeKnownBy?.toUtc();
      final kickoff = record.matchDate.toUtc();
      final seen = record.firstSeenAt.toUtc();
      final p = record.probability;
      final h = record.actualHomeGoals;
      final a = record.actualAwayGoals;
      final correct = record.status == SmartBetAnalysisStatus.correct;
      final wrong = record.status == SmartBetAnalysisStatus.wrong;
      final settled = h == null || a == null ? null
          : SmartBetAnalysisMarketSettlement.evaluate(
              market: market, homeGoals: h, awayGoals: a,
            );
      if (!record.prospectiveEligible ||
          !seen.isBefore(kickoff) || kickoff.isAfter(cutoff) ||
          known == null || !known.isAfter(kickoff) ||
          known.isAfter(cutoff) ||
          record.fixtureId <= 0 || record.country.trim().isEmpty ||
          record.league.trim().isEmpty || market.isEmpty ||
          p == null || !p.isFinite || p < 0 || p > 1 ||
          (!correct && !wrong) ||
          (correct && settled != SmartBetAnalysisSettlement.correct) ||
          (wrong && settled != SmartBetAnalysisSettlement.wrong) ||
          (record.engine == SmartBetAnalysisEngine.diego &&
              record.qualified != true) ||
          (record.engine == SmartBetAnalysisEngine.metaAi &&
              !(record.classification ?? '').startsWith('META_B67_V1_SHADOW_'))) {
        rejected++;
        continue;
      }

      final key = '${record.fixtureId}|${record.country.trim()}|'
          '${record.league.trim()}|$market';
      if (conflicts.contains(key)) continue;
      final group = grouped.putIfAbsent(key, () => {});
      final previous = group[record.engine];
      if (previous != null &&
          (previous.probability != record.probability ||
              previous.status != record.status ||
              previous.matchDate.toUtc() != kickoff ||
              previous.actualHomeGoals != h ||
              previous.actualAwayGoals != a)) {
        grouped.remove(key);
        conflicts.add(key);
        continue;
      }
      group[record.engine] = record;
    }

    // Markets of the same fixture are correlated. Count distinct fixtures
    // and average losses within each fixture before averaging over fixtures.
    final fixtureLosses = <int, List<List<double>>>{};
    final fixtureIdentity = <int, String>{};
    final inconsistentFixtures = <int>{};
    final fixtureDays = <int, DateTime>{};
    for (final group in grouped.values) {
      final smart = group[SmartBetAnalysisEngine.smartBet];
      final diego = group[SmartBetAnalysisEngine.diego];
      final meta = group[SmartBetAnalysisEngine.metaAi];
      if (smart == null || diego == null || meta == null) continue;
      // Ensure no conflicting fixture scores, outcomes or kickoff.
      if (smart.status != diego.status || smart.status != meta.status ||
          smart.actualHomeGoals != diego.actualHomeGoals ||
          smart.actualHomeGoals != meta.actualHomeGoals ||
          smart.actualAwayGoals != diego.actualAwayGoals ||
          smart.actualAwayGoals != meta.actualAwayGoals ||
          smart.matchDate.toUtc() != diego.matchDate.toUtc() ||
          smart.matchDate.toUtc() != meta.matchDate.toUtc()) {
        continue;
      }
      final actual = smart.status == SmartBetAnalysisStatus.correct
          ? 1.0 : 0.0;
      double brier(SmartBetAnalysisRecord r) {
        final delta = r.probability! - actual;
        return delta * delta;
      }
      final id = smart.fixtureId;
      final identity = '${smart.matchDate.toUtc().toIso8601String()}|'
          '${smart.country.trim()}|${smart.league.trim()}|'
          '${smart.actualHomeGoals}|${smart.actualAwayGoals}';
      final previous = fixtureIdentity.putIfAbsent(id, () => identity);
      if (previous != identity) inconsistentFixtures.add(id);
      (fixtureLosses[id] ??= []).add([brier(smart), brier(diego), brier(meta)]);
      fixtureDays[id] = GoalVdLineRomeDayWindow.dates(
        now: smart.matchDate, windowDays: 1).first;
    }

    for (final id in inconsistentFixtures) {
      fixtureLosses.remove(id);
      fixtureDays.remove(id);
    }
    final distinctFixtures = fixtureLosses.length;
    final totals = List<double>.filled(3, 0);
    var count = 0;
    for (final losses in fixtureLosses.values) {
      count += losses.length;
      for (var engine = 0; engine < totals.length; engine++) {
        totals[engine] += losses.fold<double>(0,
          (sum, row) => sum + row[engine]) / losses.length;
      }
    }
    return GoalVdLineFourthBrainValidationReport(
      completeTriplets: count,
      distinctFixtures: distinctFixtures,
      distinctMatchDays: fixtureDays.values.toSet().length,
      rejected: rejected,
      conflicts: conflicts.length + inconsistentFixtures.length,
      smartBetBrier: distinctFixtures == 0 ? null : totals[0] / distinctFixtures,
      diegoBrier: distinctFixtures == 0 ? null : totals[1] / distinctFixtures,
      metaBrier: distinctFixtures == 0 ? null : totals[2] / distinctFixtures,
    );
  }
}
