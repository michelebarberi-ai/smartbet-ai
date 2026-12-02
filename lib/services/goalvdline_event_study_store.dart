import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'football_api_service.dart';
import 'goalvdline_extra_observation_store.dart';
import 'goalvdline_extra_market_result_service.dart';
import 'goalvdline_rome_day_window.dart';
import 'goalvdline_verified_goal_timeline.dart';

/// Local research sample: one verified regulation-time timeline per fixture.
/// No bookmaker data, player identities or synthetic events.
class GoalVdLineEventSample {
  final int leagueId;
  final String league;
  final String country;
  final DateTime verifiedAt;
  final GoalVdLineVerifiedGoalTimeline timeline;

  const GoalVdLineEventSample({
    required this.leagueId, required this.league, required this.country,
    required this.verifiedAt, required this.timeline,
  });

  bool get valid => leagueId > 0 && league.trim().isNotEmpty &&
      country.trim().isNotEmpty &&
      !verifiedAt.isBefore(timeline.kickoff.add(const Duration(hours: 4)));

  Map<String, dynamic> toJson() => {
    'leagueId': leagueId, 'league': league, 'country': country,
    'verifiedAt': verifiedAt.toUtc().toIso8601String(),
    'timeline': timeline.toSnapshot(),
  };

  static GoalVdLineEventSample? fromJson(Object? raw) {
    try {
      if (raw is! Map || raw['timeline'] is! Map) return null;
      final data = Map<String, dynamic>.from(raw['timeline'] as Map);
      final fixture = data['fixture'];
      if (fixture is! Map || fixture['id'] is! int) return null;
      final kickoff = DateTime.tryParse(fixture['date']?.toString() ?? '');
      if (kickoff == null || !kickoff.isUtc) return null;
      final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(data,
        expectedFixtureId: fixture['id'] as int, expectedKickoff: kickoff);
      if (timeline == null) return null;
      final sample = GoalVdLineEventSample(
        leagueId: raw['leagueId'] as int, league: raw['league'] as String,
        country: raw['country'] as String,
        verifiedAt: DateTime.parse(raw['verifiedAt'] as String).toUtc(),
        timeline: timeline,
      );
      return sample.valid ? sample : null;
    } catch (_) {
      return null;
    }
  }
}

class GoalVdLineEventStudyReport {
  final int fixtures;
  final int days;
  final int hits;
  const GoalVdLineEventStudyReport({
    required this.fixtures, required this.days, required this.hits,
  });
  bool get sufficient => fixtures >= 100 && days >= 14;
  // Descriptive sample frequency, not match-specific prediction.
  double? get frequency => sufficient ? hits / fixtures : null;
}

class GoalVdLineEventCollectionReport {
  final int candidates;
  final int attempted;
  final int added;
  final int unavailable;
  final bool failed;
  const GoalVdLineEventCollectionReport({
    required this.candidates, required this.attempted, required this.added,
    required this.unavailable, this.failed = false,
  });
}

class GoalVdLineEventStudyStore {
  GoalVdLineEventStudyStore();
  static final instance = GoalVdLineEventStudyStore();
  static const storageKey = 'goalvdline_b82_verified_goal_timelines_v1';
  static const cursorKey = 'goalvdline_b82_verified_goal_timelines_cursor_v1';
  static const maxSamples = 3000;
  static const maxBatch = 20;
  Future<GoalVdLineEventCollectionReport>? _active;

  List<GoalVdLineEventSample> _decode(SharedPreferences prefs) {
    final raw = prefs.getString(storageKey);
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List) throw StateError('Archivio eventi non valido');
    final samples = <GoalVdLineEventSample>[];
    final seen = <int>{};
    for (final item in data) {
      final sample = GoalVdLineEventSample.fromJson(item);
      if (sample == null || !seen.add(sample.timeline.fixtureId)) {
        throw StateError('Prova eventi non valida o duplicata');
      }
      samples.add(sample);
    }
    return samples;
  }

  Future<List<GoalVdLineEventSample>> read() async =>
      List.unmodifiable(_decode(await SharedPreferences.getInstance()));

  /// Exact league and market. Never pool different leagues or include
  /// evidence acquired after the requested cutoff. The coverage gate is
  /// not a statistical validation or a permission to generate coupons.
  static GoalVdLineEventStudyReport evaluate(
    Iterable<GoalVdLineEventSample> samples, {
    required int leagueId, required String market, required DateTime asOf,
  }) {
    final unique = <int, GoalVdLineEventSample>{};
    final conflicts = <int>{};
    final days = <DateTime>{};
    if (leagueId <= 0 || !GoalVdLineVerifiedGoalTimeline.requiresTimeline(market)) {
      return const GoalVdLineEventStudyReport(fixtures: 0, days: 0, hits: 0);
    }
    for (final s in samples) {
      if (!s.valid || s.leagueId != leagueId ||
          !s.verifiedAt.isBefore(asOf)) continue;
      final id = s.timeline.fixtureId;
      final previous = unique[id];
      if (previous != null && jsonEncode(previous.timeline.toSnapshot()) !=
          jsonEncode(s.timeline.toSnapshot())) conflicts.add(id);
      unique.putIfAbsent(id, () => s);
    }
    var n = 0, hits = 0;
    for (final s in unique.values) {
      if (conflicts.contains(s.timeline.fixtureId)) continue;
      final hit = s.timeline.evaluate(market);
      if (hit == null) continue;
      n++;
      if (hit) hits++;
      days.add(GoalVdLineRomeDayWindow.dates(
        now: s.timeline.kickoff, windowDays: 1).first);
    }
    return GoalVdLineEventStudyReport(fixtures: n, days: days.length, hits: hits);
  }

  /// Bootstrap the chronology archive from completed fixtures in a selected
  /// league/season. Two bounded calls maximum per explicit user action.
  /// This is training evidence, never backfilled forecasts.
  Future<GoalVdLineEventCollectionReport> collectLeagueHistory({
    required int leagueId, required int season,
    Future<List<dynamic>> Function()? fetchSeason,
    Future<List<dynamic>> Function(List<int>)? fetchDetails,
    DateTime? now,
  }) {
    final active = _active;
    if (active != null) return active;
    final run = _collectLeagueHistory(leagueId: leagueId, season: season,
      fetchSeason: fetchSeason, fetchDetails: fetchDetails, now: now);
    _active = run;
    return run.whenComplete(() { if (identical(_active, run)) _active = null; });
  }

  Future<GoalVdLineEventCollectionReport> _collectLeagueHistory({
    required int leagueId, required int season,
    Future<List<dynamic>> Function()? fetchSeason,
    Future<List<dynamic>> Function(List<int>)? fetchDetails,
    DateTime? now,
  }) async {
    final clock = (now ?? DateTime.now()).toUtc();
    final prefs = await SharedPreferences.getInstance();
    final existing = _decode(prefs);
    if (leagueId <= 0 || existing.length >= maxSamples) {
      return const GoalVdLineEventCollectionReport(candidates: 0, attempted: 0, added: 0, unavailable: 0);
    }
    final archived = existing.map((s) => s.timeline.fixtureId).toSet();
    final candidates = <int, Map<String, dynamic>>{};
    final duplicates = <int>{};
    final service = FootballApiService();
    try {
      final rows = await (fetchSeason ?? () => service.getFinishedLeagueFixtures(
        leagueId: leagueId, season: season))().timeout(const Duration(seconds: 20));
      for (final raw in rows) {
        if (raw is! Map || raw['fixture'] is! Map || raw['league'] is! Map) continue;
        final fixture = raw['fixture'], league = raw['league'];
        final id = fixture['id'];
        final kickoff = DateTime.tryParse(fixture['date']?.toString() ?? '');
        if (id is! int || id <= 0 || archived.contains(id) ||
            league['id'] != leagueId || fixture['status'] is! Map ||
            fixture['status']['short'] != 'FT' || kickoff == null ||
            kickoff.add(const Duration(hours: 4)).isAfter(clock)) continue;
        if (candidates.containsKey(id)) duplicates.add(id);
        candidates[id] = Map<String, dynamic>.from(raw);
      }
    } catch (_) {
      return const GoalVdLineEventCollectionReport(candidates: 0, attempted: 0, added: 0, unavailable: 0, failed: true);
    }
    for (final id in duplicates) { candidates.remove(id); }
    final ids = candidates.keys.toList()..sort();
    if (ids.isEmpty) return const GoalVdLineEventCollectionReport(candidates: 0, attempted: 0, added: 0, unavailable: 0);
    final cursorName = 'goalvdline_b84_league_cursor_${leagueId}_$season';
    final cursor = prefs.getInt(cursorName);
    final index = cursor == null ? 0 : ids.indexWhere((id) => id > cursor);
    final start = index < 0 ? 0 : index;
    final capacity = maxSamples - existing.length;
    final selected = [...ids.skip(start), ...ids.take(start)]
      .take(capacity < maxBatch ? capacity : maxBatch).toList();
    final additions = <GoalVdLineEventSample>[];
    try {
      final rows = await (fetchDetails ?? service.getFixtureDetailsByIds)(selected)
        .timeout(const Duration(seconds: 20));
      final mapped = <int, Map<String, dynamic>>{};
      final repeated = <int>{};
      for (final raw in rows) {
        if (raw is! Map || raw['fixture'] is! Map) continue;
        final id = raw['fixture']['id'];
        if (id is! int || !selected.contains(id)) continue;
        if (mapped.containsKey(id)) repeated.add(id);
        mapped[id] = Map<String, dynamic>.from(raw);
      }
      final checkedAt = (now ?? DateTime.now()).toUtc();
      for (final entry in mapped.entries) {
        if (repeated.contains(entry.key)) continue;
        final original = candidates[entry.key]!;
        final raw = entry.value;
        final kickoff = DateTime.parse(original['fixture']['date'].toString());
        final league = raw['league'];
        if (league is! Map || league['id'] != leagueId ||
            original['teams'] is! Map || original['teams']['home'] is! Map ||
            original['teams']['away'] is! Map) continue;
        final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(raw,
          expectedFixtureId: entry.key, expectedKickoff: kickoff);
        final score = const GoalVdLineExtraMarketResultService().fromApiFixture(original);
        if (timeline == null || score == null ||
            timeline.homeId != original['teams']['home']['id'] ||
            timeline.awayId != original['teams']['away']['id'] ||
            !timeline.matchesScore(homeFt: score.homeAtFullTime!,
              awayFt: score.awayAtFullTime!, homeHt: score.homeAtHalfTime,
              awayHt: score.awayAtHalfTime)) continue;
        final sample = GoalVdLineEventSample(
          leagueId: leagueId, league: league['name']?.toString() ?? '',
          country: league['country']?.toString() ?? '',
          verifiedAt: checkedAt, timeline: timeline);
        if (sample.valid) additions.add(sample);
      }
    } catch (_) {
      return GoalVdLineEventCollectionReport(candidates: ids.length,
        attempted: selected.length, added: 0, unavailable: selected.length, failed: true);
    }
    if (additions.isNotEmpty && !await prefs.setString(storageKey, jsonEncode([
      ...existing.map((s) => s.toJson()), ...additions.map((s) => s.toJson()),
    ]))) throw StateError('Archivio cronologie non salvato');
    await prefs.setInt(cursorName, selected.last);
    return GoalVdLineEventCollectionReport(candidates: ids.length,
      attempted: selected.length, added: additions.length,
      unavailable: selected.length - additions.length);
  }

  /// Explicit collection only, from archived prospective observations with
  /// verified scores. One detail batch, no background or AI requests.
  Future<GoalVdLineEventCollectionReport> collect(
    Iterable<GoalVdLineExtraObservation> observations, {
    Future<List<dynamic>> Function(List<int>)? fetchDetails,
    DateTime? now,
  }) {
    final active = _active;
    if (active != null) return active;
    final run = _collect(observations, fetchDetails: fetchDetails, now: now);
    _active = run;
    return run.whenComplete(() {
      if (identical(_active, run)) _active = null;
    });
  }

  Future<GoalVdLineEventCollectionReport> _collect(
    Iterable<GoalVdLineExtraObservation> observations, {
    Future<List<dynamic>> Function(List<int>)? fetchDetails,
    DateTime? now,
  }) async {
    final clock = (now ?? DateTime.now()).toUtc();
    final prefs = await SharedPreferences.getInstance();
    final existing = _decode(prefs);
    final archived = existing.map((s) => s.timeline.fixtureId).toSet();
    final candidates = <int, GoalVdLineExtraObservation>{};
    final conflicts = <int>{};
    for (final r in observations) {
      final score = r.verified;
      if (!r.valid || r.correct == null || score == null ||
          r.resolvedAt == null || r.resolvedAt!.isAfter(clock) ||
          r.leagueId <= 0 || r.league.trim().isEmpty ||
          r.country.trim().isEmpty || archived.contains(r.fixtureId) ||
          score.homeAtHalfTime == null || score.awayAtHalfTime == null ||
          score.homeAtFullTime == null || score.awayAtFullTime == null) continue;
      final old = candidates[r.fixtureId];
      if (old != null &&
          (old.kickoff != r.kickoff || old.leagueId != r.leagueId ||
           old.league != r.league || old.country != r.country ||
           old.verified!.homeAtHalfTime != score.homeAtHalfTime ||
           old.verified!.awayAtHalfTime != score.awayAtHalfTime ||
           old.verified!.homeAtFullTime != score.homeAtFullTime ||
           old.verified!.awayAtFullTime != score.awayAtFullTime)) {
        conflicts.add(r.fixtureId);
      }
      candidates.putIfAbsent(r.fixtureId, () => r);
    }
    for (final id in conflicts) {
      candidates.remove(id);
    }
    final ids = candidates.keys.toList()..sort();
    if (ids.isEmpty || existing.length >= maxSamples) {
      return GoalVdLineEventCollectionReport(candidates: ids.length,
        attempted: 0, added: 0, unavailable: 0);
    }
    final cursor = prefs.getInt(cursorKey);
    final next = cursor == null ? 0 : ids.indexWhere((id) => id > cursor);
    final start = next < 0 ? 0 : next;
    final capacity = maxSamples - existing.length;
    final selected = [...ids.skip(start), ...ids.take(start)]
        .take(capacity < maxBatch ? capacity : maxBatch).toList();
    final fetch = fetchDetails ?? FootballApiService().getFixtureDetailsByIds;
    List<dynamic> rows;
    try {
      rows = await fetch(selected).timeout(const Duration(seconds: 20));
    } catch (_) {
      return GoalVdLineEventCollectionReport(candidates: ids.length,
        attempted: selected.length, added: 0, unavailable: selected.length,
        failed: true);
    }
    final selectedSet = selected.toSet();
    final mapped = <int, Map<String, dynamic>>{};
    final duplicates = <int>{};
    for (final row in rows) {
      if (row is! Map || row['fixture'] is! Map) continue;
      final id = row['fixture']['id'];
      if (id is! int || !selectedSet.contains(id)) continue;
      if (mapped.containsKey(id)) duplicates.add(id);
      mapped[id] = Map<String, dynamic>.from(row);
    }
    final additions = <GoalVdLineEventSample>[];
    final checkedAt = (now ?? DateTime.now()).toUtc();
    for (final entry in mapped.entries) {
      if (duplicates.contains(entry.key)) continue;
      final r = candidates[entry.key]!;
      final league = entry.value['league'];
      if (league is! Map || league['id'] != r.leagueId) continue;
      final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(entry.value,
        expectedFixtureId: r.fixtureId, expectedKickoff: r.kickoff);
      final score = r.verified!;
      if (timeline == null || !timeline.matchesScore(
        homeFt: score.homeAtFullTime!, awayFt: score.awayAtFullTime!,
        homeHt: score.homeAtHalfTime, awayHt: score.awayAtHalfTime,
      )) continue;
      final sample = GoalVdLineEventSample(leagueId: r.leagueId,
        league: r.league, country: r.country, verifiedAt: checkedAt,
        timeline: timeline);
      if (sample.valid) additions.add(sample);
    }
    if (additions.isNotEmpty &&
        !await prefs.setString(storageKey, jsonEncode([
          ...existing.map((s) => s.toJson()),
          ...additions.map((s) => s.toJson()),
        ]))) {
      throw StateError('Archivio eventi non salvato');
    }
    // Rotate across unavailable fixture IDs; keep all old samples.
    await prefs.setInt(cursorKey, selected.last);
    return GoalVdLineEventCollectionReport(candidates: ids.length,
      attempted: selected.length, added: additions.length,
      unavailable: selected.length - additions.length);
  }
}
