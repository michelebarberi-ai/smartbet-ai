part of 'scorer_candidate_service.dart';

class PlayerShotOnTargetEstimate {
  final double lambda;
  final double atLeastOne;
  final double atLeastTwo;

  const PlayerShotOnTargetEstimate({
    required this.lambda,
    required this.atLeastOne,
    required this.atLeastTwo,
  });
}

/// Conservative pre-match model for the player shots-on-target market.
///
/// The observed rate is shrunk towards a role prior before it is adjusted for
/// expected minutes and the team's attacking projection. This prevents a
/// handful of minutes or a single shot from producing extreme percentages.
class PlayerShotOnTargetModel {
  static PlayerShotOnTargetEstimate estimate({
    required double shotsOnTarget,
    required double minutes,
    required double expectedMinutes,
    required String position,
    double? teamExpectedGoals,
    bool confirmedSubstitute = false,
  }) {
    if (!shotsOnTarget.isFinite ||
        !minutes.isFinite ||
        !expectedMinutes.isFinite ||
        (teamExpectedGoals != null && (!teamExpectedGoals.isFinite || teamExpectedGoals < 0)) ||
        shotsOnTarget < 0 ||
        minutes <= 0 ||
        expectedMinutes <= 0) {
      return const PlayerShotOnTargetEstimate(
        lambda: 0,
        atLeastOne: 0,
        atLeastTwo: 0,
      );
    }

    final normalizedPosition = position.toLowerCase();
    final prior = normalizedPosition.contains('attacker') ||
            normalizedPosition.contains('forward') ||
            normalizedPosition == 'f'
        ? 0.82
        : normalizedPosition.contains('midfielder') ||
                normalizedPosition.contains('midfield') ||
                normalizedPosition == 'm'
            ? 0.38
            : normalizedPosition.contains('defender') ||
                    normalizedPosition.contains('defence') ||
                    normalizedPosition == 'd'
                ? 0.17
                : 0.34;
    final sample90 = minutes / 90.0;
    const priorMatches = 5.0;
    final shrunkRate =
        (shotsOnTarget + prior * priorMatches) / (sample90 + priorMatches);
    final attackFactor = teamExpectedGoals == null ? 1.0 : math
        .pow((teamExpectedGoals / 1.35).clamp(0.55, 2.10), 0.35)
        .clamp(0.9, 1.1).toDouble();
    var lambda = shrunkRate *
        (expectedMinutes.clamp(1.0, 90.0) / 90.0) *
        attackFactor;
    if (confirmedSubstitute) lambda *= 0.76;
    lambda = lambda.clamp(0.0, 2.80).toDouble();
    final zero = math.exp(-lambda);
    return PlayerShotOnTargetEstimate(
      lambda: lambda,
      atLeastOne: (1.0 - zero).clamp(0.0, 1.0).toDouble(),
      atLeastTwo: (1.0 - zero * (1.0 + lambda)).clamp(0.0, 1.0).toDouble(),
    );
  }
}


/// The provider's shots.on field does not identify shots off the woodwork.
class PlayerShotPick {
  final MatchModel match;
  final int id, minutes, appearances, starts, onTarget;
  final String name, team, role;
  final bool confirmed;
  final double? simulatedGoals;
  final PlayerShotOnTargetEstimate estimate;

  const PlayerShotPick._({
    required this.match, required this.id, required this.name, required this.team,
    required this.role, required this.minutes, required this.appearances,
    required this.starts, required this.onTarget, required this.confirmed,
    required this.simulatedGoals, required this.estimate,
  });

  String get label => '$name ($team, #$id)';
  String market(bool two) => 'Tiri in porta · $label · Over ${two ? "1.5" : "0.5"}';
  double probability(bool two) => two ? estimate.atLeastTwo : estimate.atLeastOne;

  static int compare(PlayerShotPick a, PlayerShotPick b) {
    final byChance = b.estimate.atLeastOne.compareTo(a.estimate.atLeastOne);
    if (byChance != 0) return byChance;
    final bySample = b.minutes.compareTo(a.minutes);
    return bySample != 0 ? bySample : a.id.compareTo(b.id);
  }

  static PlayerShotPick? _parse(Map<String, dynamic> row, MatchModel match,
      int teamId, _LineupAvailability lineup, Set<int> unavailable,
      double? simulatedGoals) {
    final player = row['player'];
    final stats = row['statistics'];
    if (player is! Map || stats is! List) return null;
    final id = player['id'], name = player['name'];
    if (id is! int || id <= 0 || name is! String || name.trim().isEmpty ||
        unavailable.contains(id) || player['injured'] == true) return null;
    final xi = lineup.startersByTeam[teamId];
    if (xi != null && !xi.contains(id)) return null;

    // Pool only season rows with the same team and a measured denominator.
    // Unknown counts never become zeros. Skip conflicting competition totals.
    final competitions = <int>{};
    var minutes = 0, games = 0, starts = 0, on = 0, roleMinutes = 0;
    var role = '';
    for (final stat in stats.whereType<Map>()) {
      final team = stat['team'], league = stat['league'];
      if (team is! Map || team['id'] != teamId || league is! Map ||
          league['season'] != match.season) continue;
      final competition = league['id'];
      final g = stat['games'], shots = stat['shots'];
      if (competition is! int || competition <= 0 || g is! Map || shots is! Map) continue;
      final m = g['minutes'], n = g['appearences'] ?? g['appearances'];
      final started = g['lineups'], position = g['position'];
      final target = shots['on'], total = shots['total'];
      if (m is! int || m <= 0 || n is! int || n < 1 || m > 120 * n ||
          started is! int || started < 0 || started > n ||
          target is! int || target < 0 || total is! int || total < target ||
          position is! String || position.trim().isEmpty) continue;
      if (!competitions.add(competition)) return null;
      if (m > roleMinutes) {
        role = position.trim();
        roleMinutes = m;
      }
      games += n;
      minutes += m;
      starts += started;
      on += target;
    }
    if (games < 5 || minutes < 270 || on == 0 ||
        role.toLowerCase().contains('keeper') || role.toUpperCase() == 'G' ||
        (xi == null && starts / games < 0.6)) return null;
    final expected = (minutes / games).clamp(1.0, 90.0).toDouble();
    final estimate = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: on.toDouble(), minutes: minutes.toDouble(),
      expectedMinutes: expected, position: role, teamExpectedGoals: simulatedGoals,
    );
    if (estimate.atLeastOne < 0.18) return null;
    return PlayerShotPick._(
      match: match, id: id, name: name.trim(), role: role, confirmed: xi != null,
      team: teamId == match.homeTeamId ? match.homeTeam : match.awayTeam,
      appearances: games, starts: starts, minutes: minutes, onTarget: on,
      simulatedGoals: simulatedGoals, estimate: estimate,
    );
  }
}

extension PlayerShots on ScorerCandidateService {
  static bool eligible(MatchModel match, DateTime now) {
    final kickoff = DateTime.tryParse(match.date);
    return match.fixtureId > 0 && match.hasTeamIds && match.homeTeamId != match.awayTeamId &&
        match.statusShort == 'NS' && match.leagueId > 0 && (match.season ?? 0) > 0 &&
        kickoff != null && kickoff.isAfter(now);
  }

  /// Optional context from the existing local archive, never a new simulation.
  static DailySimulatorForecast? contextFor(MatchModel match,
      DailySimulatorMemoryRecord? record, DateTime now) {
    if (record == null || record.quarantined || record.actual != null ||
        !eligible(match, now)) return null;
    final f = record.forecast;
    if (f.fixtureId != match.fixtureId || f.recordedAt.isAfter(now) ||
        !f.matches(match.leagueId, match.homeTeamId, match.awayTeamId,
            DateTime.parse(match.date).toUtc()) ||
        f.parameterVersion != GoalVdLineAutonomousSimulator.parameterVersion ||
        f.modelVersion != GoalVdLineAutonomousSimulator.modelVersion) return null;
    return f;
  }

  Future<List<PlayerShotPick>> shotsForMatch(MatchModel match,
      {DailySimulatorMemoryRecord? record}) async {
    if (!PlayerShots.eligible(match, DateTime.now())) return const [];
    final season = match.season!;
    final (home, away, lineup, injuries) = await (
      _playerRows(match.homeTeamId, season, strict: true),
      _playerRows(match.awayTeamId, season, strict: true),
      _fetchLineup(match.fixtureId, strict: true),
      _fetchInjuries(match.fixtureId, strict: true),
    ).wait;
    final now = DateTime.now();
    if (!PlayerShots.eligible(match, now)) return const [];
    if (lineup.teamsWithLineup.any((t) => t != match.homeTeamId && t != match.awayTeamId)) {
      throw const FormatException('Lineup for a different match');
    }
    final forecast = PlayerShots.contextFor(match, record, now);
    final picks = <int, PlayerShotPick>{};
    final repeated = <int>{};
    for (final (rows, teamId, goals) in [
      (home, match.homeTeamId, forecast?.meanHomeGoals),
      (away, match.awayTeamId, forecast?.meanAwayGoals),
    ]) {
      for (final row in rows) {
        final pick = PlayerShotPick._parse(row, match, teamId, lineup, injuries, goals);
        if (pick == null) continue;
        if (picks.containsKey(pick.id)) repeated.add(pick.id);
        picks[pick.id] = pick;
      }
    }
    return picks.values.where((p) => !repeated.contains(p.id)).toList()
      ..sort(PlayerShotPick.compare);
  }
}
