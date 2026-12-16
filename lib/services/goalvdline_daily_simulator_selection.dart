import '../ai/goalvdline_autonomous_simulator.dart';
import '../models/match_model.dart';

/// Ranking by the amount of usable, pre-match evidence, not by predictions,
/// bookmaker prices, team reputation or the outputs of other AI engines.
class DailySimulatorCandidate {
  final MatchModel match;
  final DateTime kickoff;
  final List<SimulatorMatchEvidence> history;
  final int homeMatches, awayMatches;
  const DailySimulatorCandidate({
    required this.match, required this.kickoff, required this.history,
    required this.homeMatches, required this.awayMatches,
  });
  int get balancedMatches => homeMatches < awayMatches ? homeMatches : awayMatches;
  int get teamMatches => homeMatches + awayMatches;
  int get competitionMatches => history.length;
}

class DailySimulatorSelection {
  static const target = 5;

  /// Shared eligibility rule for ranking and quota-limited history acquisition.
  static Iterable<MatchModel> eligibleFixtures(Iterable<MatchModel> fixtures,
      DateTime asOf) sync* {
    final unique = <int, MatchModel>{};
    final conflicts = <int>{};
    for (final m in fixtures) {
      final old = unique[m.fixtureId];
      if (old != null && (old.homeTeamId != m.homeTeamId ||
          old.awayTeamId != m.awayTeamId || old.leagueId != m.leagueId ||
          old.date != m.date || old.season != m.season || old.statusShort != m.statusShort ||
          old.leagueType != m.leagueType || old.isNational != m.isNational ||
          old.isFriendly != m.isFriendly || old.isEuropeanCup != m.isEuropeanCup)) {
        conflicts.add(m.fixtureId);
      }
      unique.putIfAbsent(m.fixtureId, () => m);
    }
    for (final m in unique.values) {
      final kickoff = DateTime.tryParse(m.date);
      if (conflicts.contains(m.fixtureId) || m.fixtureId <= 0 ||
          m.leagueId <= 0 || !m.hasTeamIds || m.homeTeamId == m.awayTeamId ||
          m.country.trim().isEmpty || m.league.trim().isEmpty ||
          m.statusShort != 'NS' || kickoff == null || !kickoff.isUtc ||
          !asOf.isBefore(kickoff) || m.leagueType != 'domestic' ||
          m.isNational || m.isFriendly || m.isEuropeanCup) continue;
      yield m;
    }
  }

  /// Use the same evidence requirements as the autonomous simulator.
  /// Only domestic competitions are admitted, as neutral venues are unknown.
  /// If fewer than [target] qualify, return fewer rather than invent evidence.
  static List<DailySimulatorCandidate> select({
    required Iterable<MatchModel> fixtures,
    required List<SimulatorMatchEvidence> Function(int leagueId) historyFor,
    required DateTime asOf,
    int limit = target,
  }) {
    if (limit < target || limit > 20) {
      throw ArgumentError.value(limit, 'limit');
    }
    final byLeague = <int, List<SimulatorMatchEvidence>>{};
    final selected = <DailySimulatorCandidate>[];
    for (final m in eligibleFixtures(fixtures, asOf)) {
      final kickoff = DateTime.parse(m.date);
      final rows = byLeague.putIfAbsent(m.leagueId, () {
        final evidence = <int, SimulatorMatchEvidence>{};
        final disputed = <int>{};
        for (final r in historyFor(m.leagueId)) {
          if (!r.valid || r.competition != '${m.leagueId}' ||
              !r.knownAt.isBefore(asOf)) continue;
          final old = evidence[r.fixtureId];
          if (old != null && !old.sameAs(r)) disputed.add(r.fixtureId);
          evidence.putIfAbsent(r.fixtureId, () => r);
        }
        for (final id in disputed) { evidence.remove(id); }
        return evidence.values.toList(growable: false);
      }).where((r) => r.fixtureId != m.fixtureId).toList(growable: false);
      if (rows.length < GoalVdLineAutonomousSimulator.minimumCompetitionMatches) continue;
      int count(int team) => rows.where((r) => r.homeId == team || r.awayId == team).length;
      final h = count(m.homeTeamId), a = count(m.awayTeamId);
      if (h < GoalVdLineAutonomousSimulator.minimumTeamMatches ||
          a < GoalVdLineAutonomousSimulator.minimumTeamMatches ||
          !rows.any((r) => r.homeShotsOnTarget + r.awayShotsOnTarget > 0)) continue;
      selected.add(DailySimulatorCandidate(match: m, kickoff: kickoff,
        history: List.unmodifiable(rows), homeMatches: h, awayMatches: a));
    }
    // A large league alone is not enough: prioritize the less-observed team,
    // then both teams' sample size, then the competition reference sample.
    selected.sort((a,b) {
      var order = b.balancedMatches.compareTo(a.balancedMatches);
      if (order != 0) return order;
      order = b.teamMatches.compareTo(a.teamMatches);
      if (order != 0) return order;
      order = b.competitionMatches.compareTo(a.competitionMatches);
      if (order != 0) return order;
      order = a.kickoff.compareTo(b.kickoff);
      return order != 0 ? order : a.match.fixtureId.compareTo(b.match.fixtureId);
    });
    return List.unmodifiable(selected.take(limit));
  }
}
