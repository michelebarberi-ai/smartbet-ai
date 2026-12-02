import 'goalvdline_extra_observation_store.dart';

class GoalVdLineTeamHalfProfile {
  final double homeShare, awayShare;
  final int homeMatches, awayMatches;
  const GoalVdLineTeamHalfProfile({
    required this.homeShare, required this.awayShare,
    required this.homeMatches, required this.awayMatches,
  });
  String get evidence => 'Squadre casa/trasferta: '
      '$homeMatches/$awayMatches partite; '
      'gol 1T casa ${(homeShare * 100).toStringAsFixed(1)}%, '
      'ospite ${(awayShare * 100).toStringAsFixed(1)}%; non calibrato';
}

class GoalVdLineTeamHalfResearch {
  const GoalVdLineTeamHalfResearch();

  GoalVdLineTeamHalfProfile? profile(
    Iterable<GoalVdLineExtraObservation> records, {
    required int homeId, required int awayId, required int fixtureId,
    required int leagueId, required DateTime asOf, required double prior,
  }) {
    if (homeId <= 0 || awayId <= 0 || homeId == awayId || leagueId <= 0 ||
        !prior.isFinite || prior <= 0 || prior >= 1) return null;
    final unique = <int, GoalVdLineExtraObservation>{};
    final conflicts = <int>{};
    for (final r in records) {
      final v = r.verified;
      final resolved = r.resolvedAt;
      if (r.version != GoalVdLineExtraObservation.modelVersion ||
          r.fixtureId == fixtureId || r.leagueId != leagueId ||
          resolved == null || !resolved.isBefore(asOf) ||
          !r.kickoff.isBefore(asOf) || !r.valid || v == null ||
          r.homeTeamId == null || r.awayTeamId == null ||
          r.homeTeamId! <= 0 || r.awayTeamId! <= 0 ||
          r.homeTeamId == r.awayTeamId ||
          (r.homeTeamId != homeId && r.awayTeamId != awayId)) continue;
      final h = v.homeAtHalfTime, a = v.awayAtHalfTime;
      final hf = v.homeAtFullTime, af = v.awayAtFullTime;
      if (h == null || a == null || hf == null || af == null ||
          h < 0 || a < 0 || hf < h || af < a || hf > 100 || af > 100) continue;
      final old = unique[r.fixtureId];
      if (old != null && (old.homeTeamId != r.homeTeamId ||
          old.awayTeamId != r.awayTeamId ||
          old.verified!.homeAtHalfTime != h || old.verified!.awayAtHalfTime != a ||
          old.verified!.homeAtFullTime != hf || old.verified!.awayAtFullTime != af)) {
        conflicts.add(r.fixtureId);
      }
      unique.putIfAbsent(r.fixtureId, () => r);
    }
    for (final id in conflicts) {
      unique.remove(id);
    }
    var homeMatches = 0, awayMatches = 0;
    var homeFirst = 0, awayFirst = 0, homeTotal = 0, awayTotal = 0;
    for (final r in unique.values) {
      final v = r.verified!;
      if (r.homeTeamId == homeId) homeMatches++;
      if (r.awayTeamId == awayId) awayMatches++;
      // A shared head-to-head counts once in the pooled goal observations.
      homeFirst += v.homeAtHalfTime!;
      awayFirst += v.awayAtHalfTime!;
      homeTotal += v.homeAtFullTime!;
      awayTotal += v.awayAtFullTime!;
    }
    if (homeMatches < 5 || awayMatches < 5 ||
        homeTotal < 10 || awayTotal < 10) return null;
    // Home attack + visitor defence, and vice versa, regularized to league.
    return GoalVdLineTeamHalfProfile(
      homeShare: (homeFirst + 30 * prior) / (homeTotal + 30),
      awayShare: (awayFirst + 30 * prior) / (awayTotal + 30),
      homeMatches: homeMatches, awayMatches: awayMatches,
    );
  }
}
