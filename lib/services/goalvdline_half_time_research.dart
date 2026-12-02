import 'goalvdline_extra_observation_store.dart';

class GoalVdLineHalfTimeProfile {
  final int fixtures;
  final int days;
  final int goals;
  final double firstHalfShare;
  const GoalVdLineHalfTimeProfile({
    required this.fixtures, required this.days, required this.goals,
    required this.firstHalfShare,
  });

  String get evidence => 'Modello sperimentale campionato: '
      '${(firstHalfShare * 100).toStringAsFixed(1)}% gol 1T, '
      '${fixtures} partite verificate, $days giornate; non calibrato';
}

/// Use only verified outcomes already available at forecast time.
/// Deduplicate overlapping markets and never train on the target fixture.
class GoalVdLineHalfTimeResearch {
  const GoalVdLineHalfTimeResearch();

  GoalVdLineHalfTimeProfile? profile(
    Iterable<GoalVdLineExtraObservation> records, {
    required int leagueId,
    required int fixtureId,
    required DateTime asOf,
  }) {
    if (leagueId <= 0) return null;
    final byFixture = <int, GoalVdLineExtraObservation>{};
    final conflicts = <int>{};
    for (final record in records) {
      final result = record.verified;
      final resolved = record.resolvedAt;
      if (record.version != GoalVdLineExtraObservation.modelVersion ||
          record.leagueId != leagueId || record.fixtureId == fixtureId ||
          resolved == null || !resolved.isBefore(asOf) ||
          !record.kickoff.isBefore(asOf) || !record.valid || result == null) {
        continue;
      }
      final h = result.homeAtHalfTime;
      final a = result.awayAtHalfTime;
      final hf = result.homeAtFullTime;
      final af = result.awayAtFullTime;
      if (h == null || a == null || hf == null || af == null ||
          h < 0 || a < 0 || hf < h || af < a || hf > 100 || af > 100) {
        continue;
      }
      final previous = byFixture[record.fixtureId]?.verified;
      if (previous != null &&
          (previous.homeAtHalfTime != h || previous.awayAtHalfTime != a ||
           previous.homeAtFullTime != hf || previous.awayAtFullTime != af)) {
        conflicts.add(record.fixtureId);
      }
      byFixture.putIfAbsent(record.fixtureId, () => record);
    }
    for (final id in conflicts) {
      byFixture.remove(id);
    }
    var first = 0;
    var total = 0;
    final days = <String>{};
    for (final record in byFixture.values) {
      final outcome = record.verified!;
      first += outcome.homeAtHalfTime! + outcome.awayAtHalfTime!;
      total += outcome.homeAtFullTime! + outcome.awayAtFullTime!;
      days.add(record.kickoff.toUtc().toIso8601String().substring(0, 10));
    }
    // Research guard, not a validation/promotion threshold.
    if (byFixture.length < 30 || days.length < 7 || total < 60) return null;
    // Beta-style shrinkage toward B82's fixed 45% prior (40 pseudo-goals).
    final share = (first + 18) / (total + 40);
    return GoalVdLineHalfTimeProfile(
      fixtures: byFixture.length, days: days.length,
      goals: total, firstHalfShare: share,
    );
  }
}
