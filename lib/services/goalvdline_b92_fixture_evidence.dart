import '../ai/smartbet_rating_candidate.dart';
import '../ai/goalvdline_autonomous_simulator.dart';
import 'goalvdline_brain_memory.dart';

/// B92 research cache of already-received provider responses. No network
/// methods. knownAt is local observation time, never reconstructed kickoff.
class B92FixtureObservation {
  final int fixtureId, leagueId, homeId, awayId, homeGoals, awayGoals;
  final int? homeShots, awayShots;
  final DateTime kickoff, observedAt;
  const B92FixtureObservation({
    required this.fixtureId, required this.leagueId, required this.homeId,
    required this.awayId, required this.homeGoals, required this.awayGoals,
    required this.kickoff, required this.observedAt, this.homeShots, this.awayShots,
  });
  static const source = 'API-Football FT observed by app';
  BrainOutcome get outcome => BrainOutcome(fixtureId: fixtureId,
    homeGoals: homeGoals, awayGoals: awayGoals, kickoff: kickoff,
    knownAt: observedAt, source: source);

  bool sameScore(B92FixtureObservation o) => leagueId == o.leagueId &&
    homeId == o.homeId && awayId == o.awayId && kickoff == o.kickoff &&
    homeGoals == o.homeGoals && awayGoals == o.awayGoals;

  // Venue is an explicit research assumption for domestic leagues only;
  // no neutral venue fact is inferred from an absent API field.
  SmartBetRatingResult get rating => SmartBetRatingResult(
    fixtureId: fixtureId, homeId: homeId, awayId: awayId,
    homeGoals: homeGoals, awayGoals: awayGoals, competition: '$leagueId',
    source: source, kickoff: kickoff, knownAt: observedAt, neutral: false);

  SimulatorMatchEvidence? get shots {
    final h = homeShots, a = awayShots;
    if (h == null || a == null) return null;
    final row = SimulatorMatchEvidence(fixtureId: fixtureId,
      homeId: homeId, awayId: awayId, homeGoals: homeGoals, awayGoals: awayGoals,
      homeShotsOnTarget: h, awayShotsOnTarget: a, competition: '$leagueId',
      source: source, kickoff: kickoff, knownAt: observedAt);
    return row.valid ? row : null;
  }

  static int? _int(dynamic value) => value is int ? value : null;
  static B92FixtureObservation? parse(dynamic raw, DateTime observedAt) {
    if (raw is! Map) return null;
    final fixture = raw['fixture'], league = raw['league'],
      teams = raw['teams'], goals = raw['goals'];
    if (fixture is! Map || league is! Map || teams is! Map || goals is! Map) {
      return null;
    }
    final status = fixture['status'], home = teams['home'], away = teams['away'];
    if (status is! Map || status['short'] != 'FT' || home is! Map || away is! Map) {
      return null;
    }
    final id = _int(fixture['id']), lid = _int(league['id']),
      h = _int(home['id']), a = _int(away['id']),
      hg = _int(goals['home']), ag = _int(goals['away']);
    final kickoff = DateTime.tryParse(fixture['date']?.toString() ?? '');
    if (id == null || lid == null || h == null || a == null ||
        hg == null || ag == null || kickoff == null || !kickoff.isUtc ||
        id <= 0 || lid <= 0 || h <= 0 || a <= 0 || h == a ||
        hg < 0 || ag < 0 ||
        observedAt.difference(kickoff) < const Duration(hours: 2)) return null;
    final score = raw['score'];
    if (score is Map && score['fulltime'] is Map) {
      final full = score['fulltime'] as Map;
      if (full['home'] != hg || full['away'] != ag) return null;
    }
    final shots = <int, int>{}, bad = <int>{};
    final stats = raw['statistics'];
    if (stats is List) {
      for (final block in stats) {
        if (block is! Map || block['team'] is! Map || block['statistics'] is! List) {
          continue;
        }
        final team = _int((block['team'] as Map)['id']);
        if (team == null || (team != h && team != a)) continue;
        for (final stat in block['statistics'] as List) {
          if (stat is! Map || stat['type'] != 'Shots on Goal') continue;
          final value = _int(stat['value']);
          if (value == null || value < 0 || value > 50 ||
              (shots.containsKey(team) && shots[team] != value)) {
            bad.add(team);
          } else {
            shots[team] = value;
          }
        }
      }
    }
    return B92FixtureObservation(fixtureId: id, leagueId: lid, homeId: h,
      awayId: a, homeGoals: hg, awayGoals: ag, kickoff: kickoff,
      observedAt: observedAt, homeShots: bad.contains(h) ? null : shots[h],
      awayShots: bad.contains(a) ? null : shots[a]);
  }
}

/// Bounded in-process cache. Preserve earliest score observation. Shot data
/// have their own observation timestamp; a later detail cannot be backdated.
class B92FixtureEvidenceCache {
  static final instance = B92FixtureEvidenceCache();
  static const maxRows = 8000;
  final _scores = <int, B92FixtureObservation>{};
  final _shots = <int, B92FixtureObservation>{};
  final _conflicts = <int>{};
  final _shotConflicts = <int>{};

  List<BrainOutcome> ingest(Iterable<dynamic> rows, {required DateTime observedAt}) {
    final outcomes = <BrainOutcome>[];
    for (final raw in rows) {
      final r = B92FixtureObservation.parse(raw, observedAt);
      if (r == null) continue;
      outcomes.add(r.outcome);
      final previous = _scores[r.fixtureId];
      if (previous != null && !previous.sameScore(r)) {
        _conflicts.add(r.fixtureId);
        continue;
      }
      if (previous == null && _scores.length >= maxRows) continue;
      if (previous == null || r.observedAt.isBefore(previous.observedAt)) {
        _scores[r.fixtureId] = r;
      }
      if (r.shots == null) continue;
      final oldShots = _shots[r.fixtureId];
      if (oldShots != null &&
          (oldShots.homeShots != r.homeShots || oldShots.awayShots != r.awayShots)) {
        _shotConflicts.add(r.fixtureId);
        continue;
      }
      if (oldShots == null || r.observedAt.isBefore(oldShots.observedAt)) {
        _shots[r.fixtureId] = r;
      }
    }
    return outcomes;
  }

  List<SmartBetRatingResult> ratings(int league, DateTime asOf) => [
    for (final r in _scores.values)
      if (r.leagueId == league && r.observedAt.isBefore(asOf) &&
          !_conflicts.contains(r.fixtureId)) r.rating,
  ];
  List<SimulatorMatchEvidence> shotHistory(int league, DateTime asOf) => [
    for (final r in _shots.values)
      if (r.leagueId == league && r.observedAt.isBefore(asOf) &&
          !_conflicts.contains(r.fixtureId) && !_shotConflicts.contains(r.fixtureId))
        r.shots!,
  ];
}
