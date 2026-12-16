import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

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

  Map<String,dynamic> toJson() => {
    'fixture': fixtureId, 'league': leagueId, 'home': homeId, 'away': awayId,
    'hg': homeGoals, 'ag': awayGoals, 'hs': homeShots, 'as': awayShots,
    'kickoff': kickoff.toUtc().toIso8601String(),
    'observed': observedAt.toUtc().toIso8601String(),
  };

  factory B92FixtureObservation.fromJson(Map<String,dynamic> j) {
    final r = B92FixtureObservation(fixtureId: j['fixture'] as int,
      leagueId: j['league'] as int, homeId: j['home'] as int, awayId: j['away'] as int,
      homeGoals: j['hg'] as int, awayGoals: j['ag'] as int,
      homeShots: j['hs'] as int?, awayShots: j['as'] as int?,
      kickoff: DateTime.parse(j['kickoff'] as String),
      observedAt: DateTime.parse(j['observed'] as String));
    if (r.leagueId <= 0 || !r.rating.valid || !r.kickoff.isUtc ||
        !r.observedAt.isUtc || r.observedAt.difference(r.kickoff) < const Duration(hours: 2) ||
        [r.homeShots,r.awayShots].any((n)=>n != null && (n<0 || n>50))) {
      throw const FormatException('Invalid B92 fixture archive');
    }
    return r;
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

/// Bounded local evidence cache. Preserve earliest score observation. Shot data
/// have their own observation timestamp; a later detail cannot be backdated.
class B92FixtureEvidenceCache {
  static final instance = B92FixtureEvidenceCache(persistent: true);
  static const storageKey = 'goalvdline_b92_fixture_evidence_v1';
  final bool persistent;
  B92FixtureEvidenceCache({this.persistent = false});
  Future<void> _tail = Future<void>.value();
  bool _loaded = false;
  bool _dirty = false;

  Future<T> _serial<T>(Future<T> Function() work) {
    final next = _tail.then((_) => work());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<void> _load() async {
    if (_loaded || !persistent) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String,dynamic>;
      if (j['schema'] != 1) throw const FormatException('Unknown B92 archive schema');
      Map<int,B92FixtureObservation> decode(dynamic list) {
        final rows = <int,B92FixtureObservation>{};
        for (final item in list as List) {
          final r = B92FixtureObservation.fromJson(Map<String,dynamic>.from(item as Map));
          if (rows.containsKey(r.fixtureId) || rows.length >= maxRows) {
            throw const FormatException('Duplicate or oversized B92 archive');
          }
          rows[r.fixtureId] = r;
        }
        return rows;
      }
      final scores = decode(j['scores']), shots = decode(j['shots']);
      final conflicts = (j['conflicts'] as List).cast<int>().toSet();
      final shotConflicts = (j['shotConflicts'] as List).cast<int>().toSet();
      if (shots.entries.any((e) => scores[e.key] == null ||
          !scores[e.key]!.sameScore(e.value) || e.value.shots == null) ||
          conflicts.any((id) => !scores.containsKey(id)) ||
          shotConflicts.any((id) => !shots.containsKey(id))) {
        throw const FormatException('Inconsistent B92 archive');
      }
      _scores.addAll(scores); _shots.addAll(shots);
      _conflicts.addAll(conflicts); _shotConflicts.addAll(shotConflicts);
    }
    _loaded = true;
  }

  Future<void> initialize() => _serial(_load);

  /// Serialized load/merge/save. In-memory test caches retain the synchronous
  /// API; production callers must use this method so no feed overwrites disk.
  Future<List<BrainOutcome>> observe(Iterable<dynamic> rows, {
    required DateTime observedAt,
  }) => _serial(() async {
    await _load();
    final outcomes = ingest(rows, observedAt: observedAt);
    if (persistent && _dirty) {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(storageKey, jsonEncode({
        'schema':1, 'scores':_scores.values.map((r)=>r.toJson()).toList(),
        'shots':_shots.values.map((r)=>r.toJson()).toList(),
        'conflicts':_conflicts.toList(), 'shotConflicts':_shotConflicts.toList(),
      }));
      if (!ok) throw StateError('B92 fixture archive write failed');
      _dirty = false;
    }
    return outcomes;
  });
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
        if (_conflicts.add(r.fixtureId)) _dirty = true;
        continue;
      }
      if (previous == null && _scores.length >= maxRows) continue;
      if (previous == null || r.observedAt.isBefore(previous.observedAt)) {
        _scores[r.fixtureId] = r;
        _dirty = true;
      }
      if (r.shots == null) continue;
      final oldShots = _shots[r.fixtureId];
      if (oldShots != null &&
          (oldShots.homeShots != r.homeShots || oldShots.awayShots != r.awayShots)) {
        if (_shotConflicts.add(r.fixtureId)) _dirty = true;
        continue;
      }
      if (oldShots == null || r.observedAt.isBefore(oldShots.observedAt)) {
        _shots[r.fixtureId] = r;
        _dirty = true;
      }
    }
    return outcomes;
  }

  List<SmartBetRatingResult> ratings(int league, DateTime asOf) => [
    for (final r in _scores.values)
      if (r.leagueId == league && r.observedAt.isBefore(asOf) &&
          !_conflicts.contains(r.fixtureId)) r.rating,
  ];
  bool isScoreDisputed(int fixtureId) => _conflicts.contains(fixtureId);
  /// Read verified scores without treating missing shots as observations.
  List<SimulatorMatchEvidence> scoreHistory(int league, DateTime asOf) => [
    for (final r in _scores.values)
      if (r.leagueId == league && r.observedAt.isBefore(asOf) && !_conflicts.contains(r.fixtureId))
        SimulatorMatchEvidence.scoreResult(fixtureId:r.fixtureId, homeId:r.homeId,
          awayId:r.awayId, homeGoals:r.homeGoals, awayGoals:r.awayGoals,
          competition:'$league', source:B92FixtureObservation.source,
          kickoff:r.kickoff, knownAt:r.observedAt),
  ];
  List<SimulatorMatchEvidence> shotHistory(int league, DateTime asOf) => [
    for (final r in _shots.values)
      if (r.leagueId == league && r.observedAt.isBefore(asOf) &&
          !_conflicts.contains(r.fixtureId) && !_shotConflicts.contains(r.fixtureId))
        r.shots!,
  ];
}
