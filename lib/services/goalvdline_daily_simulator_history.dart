import '../ai/goalvdline_autonomous_simulator.dart';
import '../models/match_model.dart';
import 'api_rate_limiter.dart';
import 'football_api_service.dart';
import 'goalvdline_b92_fixture_evidence.dart';
import 'goalvdline_daily_simulator_selection.dart';

typedef DailySeasonLoader = Future<List<dynamic>> Function(int league, int season);
typedef DailyDetailsLoader = Future<List<dynamic>> Function(List<int> ids);

class DailySimulatorEvidenceResult {
  final DateTime asOf;
  final List<DailySimulatorCandidate> candidates;
  final int eligibleFixtures, seasonRequests, detailRequests, failedRequests;
  final bool providerPaused;
  const DailySimulatorEvidenceResult({
    required this.asOf, required this.candidates, required this.eligibleFixtures,
    required this.seasonRequests, required this.detailRequests,
    required this.failedRequests, required this.providerPaused,
  });
}

/// Explicit, bounded foreground acquisition. The simulator receives only
/// validated historical observations. No odds or other AI engines.
/// Ranking covers the available verified cache and any evidence retrieved
/// within this run's budget, not every possible provider record.
class DailySimulatorHistory {
  static const maxSeasonRequests = 6;
  static const maxDetailRequests = 12;
  static const maxDetailsPerLeague = 2;
  static const batchSize = 20;
  static const maxScoreRowsPerSeason = 100;
  // Score-only acquisition remains local to this simulator instance; it must
  // not flood the other engines' shared learning archive.
  final _scoreCache = B92FixtureEvidenceCache();
  final _disputedScores = <int>{};

  final B92FixtureEvidenceCache cache;
  final DailySeasonLoader loadSeason;
  final DailyDetailsLoader loadDetails;
  final DateTime Function() clock;
  final bool Function() coolingDown;

  DailySimulatorHistory({
    required this.cache, required this.loadSeason, required this.loadDetails,
    required this.clock, required this.coolingDown,
  });

  factory DailySimulatorHistory.production() {
    final api = FootballApiService();
    return DailySimulatorHistory(
      cache: B92FixtureEvidenceCache.instance,
      loadSeason: (league, season) => api.getFinishedLeagueFixtures(
        leagueId: league, season: season, observeResearch: false),
      loadDetails: (ids) => api.getFixtureDetailsByIds(ids, observeResearch: false),
      clock: () => DateTime.now().toUtc(),
      coolingDown: () => ApiRateLimiter.isCoolingDown,
    );
  }

  /// Call only after the user starts a simulation. The cache-only path
  /// requires no provider calls, even if fewer than five fixtures qualify.
  Future<DailySimulatorEvidenceResult> collect(Iterable<MatchModel> fixtures, {
    bool enrich = true,
    void Function(String message)? onProgress,
    bool Function()? cancelled,
  }) async {
    final calendar = fixtures.toList(growable: false);
    await cache.initialize();
    var seasonRequests = 0, detailRequests = 0, failedRequests = 0;
    bool stopped() => coolingDown() || (cancelled?.call() ?? false);
    List<DailySimulatorCandidate> choose(DateTime now, {bool reduced = false}) =>
      DailySimulatorSelection.select(fixtures: calendar,
        historyFor: (league) => cache.shotHistory(league, now), asOf: now,
        scoreHistoryFor: reduced ? (league) => [
          ...cache.scoreHistory(league, now), ..._scoreCache.scoreHistory(league, now),
        ].where((r) => !_disputedScores.contains(r.fixtureId) &&
          !cache.isScoreDisputed(r.fixtureId) && !_scoreCache.isScoreDisputed(r.fixtureId)).toList() : null);
    final initialTime = clock().toUtc();
    final initial = choose(initialTime);
    final covered = initial.map((c) => c.match.fixtureId).toSet();
    if (enrich && initial.length < DailySimulatorSelection.target && !stopped()) {
      // Only request explicitly identified seasons from eligible fixtures.
      final grouped = <(int, int), List<MatchModel>>{};
      for (final m in DailySimulatorSelection.eligibleFixtures(calendar, initialTime)) {
        final season = m.season;
        if (season == null || season < 2000 || season > initialTime.year) continue;
        grouped.putIfAbsent((m.leagueId, season), () => []).add(m);
      }
      final groups = grouped.entries.toList()..sort((a,b) {
        final aNeed = a.value.where((m) => !covered.contains(m.fixtureId)).length;
        final bNeed = b.value.where((m) => !covered.contains(m.fixtureId)).length;
        final order = bNeed.compareTo(aNeed);
        if (order != 0) return order;
        final league = a.key.$1.compareTo(b.key.$1);
        return league != 0 ? league : b.key.$2.compareTo(a.key.$2);
      });
      // Current provider seasons first; previous season only for a remaining
      // uncovered competition, within the original global request budget.
      final attempts = [...groups, for (final g in groups)
        if (g.key.$2 > 2000) MapEntry((g.key.$1, g.key.$2 - 1), g.value)];
      final attempted = <(int,int)>{};
      for (final group in attempts) {
        if (!attempted.add(group.key)) continue;
        if (stopped() || seasonRequests >= maxSeasonRequests ||
            detailRequests >= maxDetailRequests ||
            choose(clock().toUtc()).length >= DailySimulatorSelection.target) break;
        final league = group.key.$1, season = group.key.$2;
        final currentlyCovered = choose(clock().toUtc()).map((c) => c.match.fixtureId).toSet();
        if (group.value.every((m) => currentlyCovered.contains(m.fixtureId))) continue;
        final active = group.value.where((m) => clock().toUtc()
          .isBefore(DateTime.parse(m.date))).toList();
        if (active.isEmpty) continue;
        final teams = {for (final m in active) ...[m.homeTeamId, m.awayTeamId]};
        onProgress?.call('Raccolta storico: ${active.first.league}');
        List<dynamic> list;
        seasonRequests++;
        try {
          list = await loadSeason(league, season);
        } catch (_) {
          failedRequests++;
          continue;
        }
        if (stopped()) break;
        final observed = clock().toUtc();
        final rows = <int, B92FixtureObservation>{};
        final rawRows = <int, dynamic>{};
        final disputed = <int>{};
        for (final raw in list) {
          final r = B92FixtureObservation.parse(raw, observed);
          if (r == null || r.leagueId != league || raw['league']['season'] != season) continue;
          final previous = rows[r.fixtureId];
          if (previous != null && !previous.sameScore(r)) _disputedScores.add(r.fixtureId);
          if (previous != null && (!previous.sameScore(r) ||
              (previous.shots != null && r.shots != null &&
                (previous.homeShots != r.homeShots || previous.awayShots != r.awayShots)))) {
            disputed.add(r.fixtureId);
            continue;
          }
          if (previous == null || (previous.shots == null && r.shots != null)) {
            rows[r.fixtureId] = r;
            rawRows[r.fixtureId] = raw;
          }
        }
        // Exclude contradictory rows; score conflicts are also retained in
        // _disputedScores for the lifetime of the simulator service.
        for (final id in disputed) { rows.remove(id); rawRows.remove(id); }
        final scoreRows = rows.values.toList()..sort((a,b) {
          final rank = ((teams.contains(b.homeId)?1:0)+(teams.contains(b.awayId)?1:0))
            .compareTo((teams.contains(a.homeId)?1:0)+(teams.contains(a.awayId)?1:0));
          if (rank != 0) return rank;
          final date = b.kickoff.compareTo(a.kickoff);
          return date != 0 ? date : a.fixtureId.compareTo(b.fixtureId);
        });
        await _scoreCache.observe([for (final r in scoreRows.take(maxScoreRowsPerSeason))
          rawRows[r.fixtureId]], observedAt:observed);

        final existing = cache.shotHistory(league, observed);
        final known = {for (final r in existing) r.fixtureId};
        final counts = <int,int>{for (final team in teams) team: 0};
        for (final r in existing) {
          for (final team in [r.homeId,r.awayId]) {
            if (counts.containsKey(team)) counts[team] = counts[team]! + 1;
          }
        }
        // Select a bounded, balanced sample: fill missing team observations
        // first, then recent league reference observations. Already observed
        // shot rows do not consume detail requests again.
        final pending = rows.values.where((r) => !known.contains(r.fixtureId)).toList();
        final chosen = <B92FixtureObservation>[];
        int priority(B92FixtureObservation r) {
          var p = 0;
          for (final team in [r.homeId,r.awayId]) {
            if (!teams.contains(team)) continue;
            final n = counts[team]!;
            p += n < GoalVdLineAutonomousSimulator.minimumTeamMatches ? 100 - n : 1;
          }
          return p;
        }
        while (pending.isNotEmpty && chosen.length < maxDetailsPerLeague * batchSize) {
          pending.sort((a,b) {
            final score = priority(b).compareTo(priority(a));
            if (score != 0) return score;
            final date = b.kickoff.compareTo(a.kickoff);
            return date != 0 ? date : a.fixtureId.compareTo(b.fixtureId);
          });
          final row = pending.removeAt(0);
          chosen.add(row);
          for (final team in [row.homeId,row.awayId]) {
            if (counts.containsKey(team)) counts[team] = counts[team]! + 1;
          }
        }
        // Retain genuine shot data already included in the season response.
        // Do not fill the shared archive with an entire season of score-only rows.
        await cache.observe([
          for (final r in chosen) if (r.shots != null) rawRows[r.fixtureId],
        ], observedAt: observed);
        final need = chosen.where((r) => r.shots == null).toList();
        for (var i = 0; i < need.length && !stopped() &&
            detailRequests < maxDetailRequests; i += batchSize) {
          final batch = need.skip(i).take(batchSize).toList();
          final expected = {for (final r in batch) r.fixtureId: r};
          detailRequests++;
          List<dynamic> details;
          try {
            details = await loadDetails(expected.keys.toList());
          } catch (_) {
            failedRequests++;
            continue;
          }
          if (cancelled?.call() ?? false) break;
          final received = clock().toUtc();
          // Ignore unsolicited matches and mismatched teams, dates or results.
          // Let the cache quarantine contradictory shot observations.
          final verified = <dynamic>[];
          for (final raw in details) {
            final r = B92FixtureObservation.parse(raw, received);
            if (r == null || r.shots == null) continue;
            final wanted = expected[r.fixtureId];
            if (wanted != null && wanted.sameScore(r)) verified.add(raw);
          }
          await cache.observe(verified, observedAt: received);
        }
      }
    }
    final asOf = clock().toUtc();
    return DailySimulatorEvidenceResult(
      asOf: asOf, candidates: choose(asOf, reduced:true),
      eligibleFixtures: DailySimulatorSelection.eligibleFixtures(calendar, asOf).length,
      seasonRequests: seasonRequests, detailRequests: detailRequests,
      failedRequests: failedRequests, providerPaused: coolingDown(),
    );
  }
}
