import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/match_model.dart';
import 'football_api_service.dart';
import 'goalvdline_extra_market_result_service.dart';
import 'goalvdline_extra_markets_service.dart';
import 'goalvdline_rome_day_window.dart';
import 'goalvdline_verified_goal_timeline.dart';

/// B82: immutable, local-only prospective observations, isolated from the
/// official learning store. Never infer an outcome from odds or a user slip.
class GoalVdLineExtraObservation {
  final int fixtureId;
  final int leagueId;
  final int? homeTeamId;
  final int? awayTeamId;
  final String league;
  final String country;
  final String market;
  final double probability;
  final DateTime kickoff;
  final DateTime recordedAt;
  final DateTime? resolvedAt;
  final bool? correct;
  final GoalVdLineVerifiedExtraOutcome? verified;
  final GoalVdLineVerifiedGoalTimeline? timeline;

  static const modelVersion = 'B82_POISSON_45_55_V1';
  static const empiricalHalfVersion = 'B83_LEAGUE_HALF_SHRINKAGE_V1';
  static const teamHalfVersion = 'B83_TEAM_VENUE_HALF_V1';
  static const eventVersion = 'B84_EVENT_CATEGORICAL_V1';
  final String version;

  const GoalVdLineExtraObservation({
    required this.fixtureId, required this.leagueId,
    required this.league, required this.country,
    required this.market, required this.probability,
    required this.kickoff, required this.recordedAt,
    this.resolvedAt, this.correct, this.verified, this.timeline,
    this.version = modelVersion,
    this.homeTeamId, this.awayTeamId,
  });

  String get key => '$version|$fixtureId|$market';

  bool get valid => (version == modelVersion ||
      (version == eventVersion && GoalVdLineVerifiedGoalTimeline.requiresTimeline(market)) ||
      ((version == empiricalHalfVersion || version == teamHalfVersion) &&
          GoalVdLineExtraMarketsService.supportsHalfResearch(market))) &&
      fixtureId > 0 &&
      GoalVdLineExtraMarketsService.isExtraMarket(market) &&
      probability.isFinite && probability >= 0 && probability <= 1 &&
      recordedAt.isBefore(kickoff) &&
      ((correct == null && resolvedAt == null && verified == null) ||
        (correct != null && resolvedAt != null && verified != null &&
            !resolvedAt!.isBefore(kickoff.add(const Duration(hours: 4))) &&
            (version == eventVersion
                ? timeline != null && timeline!.fixtureId == fixtureId &&
                    timeline!.kickoff == kickoff &&
                    timeline!.homeId == homeTeamId && timeline!.awayId == awayTeamId &&
                    timeline!.matchesScore(
                      homeFt: verified!.homeAtFullTime ?? -1,
                      awayFt: verified!.awayAtFullTime ?? -1,
                      homeHt: verified!.homeAtHalfTime,
                      awayHt: verified!.awayAtHalfTime) &&
                    timeline!.evaluate(market) == correct
                : const GoalVdLineExtraMarketResultService().evaluate(
                    market: market, verified: verified!,
                  ) == (correct! ? GoalVdLineExtraSettlement.correct
                      : GoalVdLineExtraSettlement.wrong))));

  static List<GoalVdLineExtraObservation> capture(
    MatchModel match, List<GoalVdLineExtraMarketEstimate> estimates,
    {required DateTime recordedAt, String version = modelVersion}
  ) {
    final kickoff = DateTime.tryParse(match.date)?.toUtc();
    final status = match.statusShort.trim().toUpperCase();
    if (kickoff == null || !recordedAt.toUtc().isBefore(kickoff) ||
        (status.isNotEmpty && status != 'NS') || match.fixtureId <= 0) return const [];
    return [
      for (final estimate in estimates)
        if (estimate.experimental && estimate.probabilityPercent != null &&
            estimate.probabilityPercent!.isFinite &&
            estimate.probabilityPercent! >= 0 &&
            estimate.probabilityPercent! <= 100)
          GoalVdLineExtraObservation(
            fixtureId: match.fixtureId, leagueId: match.leagueId,
            league: match.league, country: match.country,
            homeTeamId: match.homeTeamId, awayTeamId: match.awayTeamId,
            market: estimate.market,
            probability: estimate.probabilityPercent! / 100,
            kickoff: kickoff, recordedAt: recordedAt.toUtc(), version: version,
          ),
    ];
  }

  GoalVdLineExtraObservation resolve(bool hit, DateTime at,
      GoalVdLineVerifiedExtraOutcome outcome, {GoalVdLineVerifiedGoalTimeline? timeline}) =>
      GoalVdLineExtraObservation(
        fixtureId: fixtureId, leagueId: leagueId, league: league,
        country: country, market: market, probability: probability,
        homeTeamId: homeTeamId, awayTeamId: awayTeamId,
        kickoff: kickoff, recordedAt: recordedAt,
        correct: hit, resolvedAt: at.toUtc(), verified: outcome, version: version,
        timeline: timeline,
      );

  Map<String, Object?> toJson() => {
    'version': version, 'fixture': fixtureId, 'leagueId': leagueId,
    'league': league, 'country': country, 'market': market,
    if (homeTeamId != null) 'homeTeamId': homeTeamId,
    if (awayTeamId != null) 'awayTeamId': awayTeamId,
    'p': probability, 'kickoff': kickoff.toIso8601String(),
    'recordedAt': recordedAt.toIso8601String(),
    'resolvedAt': resolvedAt?.toIso8601String(), 'correct': correct,
    if (timeline != null) 'timeline': timeline!.toSnapshot(),
    if (verified != null) 'verified': {
      'hht': verified!.homeAtHalfTime, 'aht': verified!.awayAtHalfTime,
      'hft': verified!.homeAtFullTime, 'aft': verified!.awayAtFullTime,
      'corners': verified!.totalCorners, 'shots': verified!.totalShotsOnTarget,
    },
  };

  static GoalVdLineExtraObservation? fromJson(Object? value) {
    try {
      if (value is! Map ||
          (value['version'] != modelVersion && value['version'] != empiricalHalfVersion &&
              value['version'] != teamHalfVersion && value['version'] != eventVersion)) return null;
      final v = value['verified'];
      final r = GoalVdLineExtraObservation(
        version: value['version'] as String,
        fixtureId: value['fixture'] as int,
        homeTeamId: value['homeTeamId'] as int?,
        awayTeamId: value['awayTeamId'] as int?,
        leagueId: value['leagueId'] as int,
        league: value['league'] as String,
        country: value['country'] as String,
        market: value['market'] as String,
        probability: (value['p'] as num).toDouble(),
        kickoff: DateTime.parse(value['kickoff'] as String).toUtc(),
        recordedAt: DateTime.parse(value['recordedAt'] as String).toUtc(),
        resolvedAt: value['resolvedAt'] == null ? null :
            DateTime.parse(value['resolvedAt'] as String).toUtc(),
        correct: value['correct'] as bool?,
        timeline: value['timeline'] is Map ? GoalVdLineVerifiedGoalTimeline.fromFixture(
          Map<String, dynamic>.from(value['timeline'] as Map),
          expectedFixtureId: value['fixture'] as int,
          expectedKickoff: DateTime.parse(value['kickoff'] as String).toUtc(),
        ) : null,
        verified: v is Map ? GoalVdLineVerifiedExtraOutcome(
          homeAtHalfTime: v['hht'] as int?, awayAtHalfTime: v['aht'] as int?,
          homeAtFullTime: v['hft'] as int?, awayAtFullTime: v['aft'] as int?,
          totalCorners: v['corners'] as int?, totalShotsOnTarget: v['shots'] as int?,
        ) : null,
      );
      return r.valid ? r : null;
    } catch (_) {
      return null;
    }
  }
}

class GoalVdLineExtraEvidence {
  final int observations, resolved, correct, fixtures, days;
  final double? brier, meanProbability;
  const GoalVdLineExtraEvidence({
    required this.observations, required this.resolved,
    required this.correct, required this.fixtures, required this.days,
    this.brier, this.meanProbability,
  });
  double? get accuracy => resolved == 0 ? null : correct / resolved;
  // Coverage is NOT approval, calibration or a promotion gate.
  bool get enoughForResearch => fixtures >= 100 && days >= 14;

  factory GoalVdLineExtraEvidence.fromRecords(
    Iterable<GoalVdLineExtraObservation> records,
  ) {
    final unique = <String, GoalVdLineExtraObservation>{};
    for (final r in records) {
      if (r.valid) unique.putIfAbsent(r.key, () => r);
    }
    final settled = unique.values.where((r) => r.correct != null).toList();
    var brier = 0.0, sumP = 0.0, hits = 0;
    for (final r in settled) {
      if (r.correct!) hits++;
      final error = r.probability - (r.correct! ? 1 : 0);
      brier += error * error;
      sumP += r.probability;
    }
    return GoalVdLineExtraEvidence(
      observations: unique.length, resolved: settled.length, correct: hits,
      fixtures: settled.map((r) => r.fixtureId).toSet().length,
      days: settled.map((r) => GoalVdLineRomeDayWindow.dates(
        now: r.kickoff, windowDays: 1).first).toSet().length,
      brier: settled.isEmpty ? null : brier / settled.length,
      meanProbability: settled.isEmpty ? null : sumP / settled.length,
    );
  }
}

/// One local archive. Serialization prevents competing read/modify/write
/// operations from losing records. A corrupt file is never silently replaced.
class GoalVdLineExtraObservationStore {
  GoalVdLineExtraObservationStore();
  static final instance = GoalVdLineExtraObservationStore();
  static const storageKey = 'goalvdline_extra_observations_v82';
  static const maximumRecords = 25000;
  static const _cursorKey = 'goalvdline_extra_resolution_cursor_v82';
  static const _daysPerRefresh = 7;
  static const _eventCursorKey = 'goalvdline_b84_event_resolution_cursor';
  Future<int>? _resolutionInFlight;
  Future<void> _tail = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() work) {
    final next = _tail.then((_) => work());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  List<GoalVdLineExtraObservation> _decode(SharedPreferences prefs) {
    final raw = prefs.getString(storageKey);
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List) throw StateError('Archivio sperimentale non valido');
    final records = <GoalVdLineExtraObservation>[];
    for (final item in data) {
      final r = GoalVdLineExtraObservation.fromJson(item);
      if (r == null) throw StateError('Record sperimentale non valido');
      records.add(r);
    }
    return records;
  }

  Future<void> _save(SharedPreferences prefs,
      Iterable<GoalVdLineExtraObservation> records) async {
    if (!await prefs.setString(storageKey,
        jsonEncode(records.map((r) => r.toJson()).toList()))) {
      throw StateError('Salvataggio archivio sperimentale non riuscito');
    }
  }

  Future<List<GoalVdLineExtraObservation>> read() => _serial(() async {
    final prefs = await SharedPreferences.getInstance();
    return List.unmodifiable(_decode(prefs));
  });

  Future<int> append(Iterable<GoalVdLineExtraObservation> incoming) =>
      _serial(() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = _decode(prefs);
    final records = {for (final r in existing) r.key: r};
    final count = records.length;
    for (final r in incoming) {
      if (r.valid && r.correct == null) {
        records.putIfAbsent(r.key, () => r);
      }
    }
    if (records.length > maximumRecords) {
      throw StateError('Archivio sperimentale pieno; nessun record cancellato');
    }
    if (records.length != count) await _save(prefs, records.values);
    return records.length - count;
  });

  Future<int> resolvePending({
    DateTime? now,
    Future<List<dynamic>> Function(DateTime)? fetchByDate,
    bool includeEventDetails = false,
    Future<List<dynamic>> Function(List<int>)? fetchEventDetails,
  }) {
    // Home refresh and manual history refresh share the same in-flight work.
    final active = _resolutionInFlight;
    if (active != null) return active;
    final run = _resolvePending(now: now, fetchByDate: fetchByDate,
      includeEventDetails: includeEventDetails, fetchEventDetails: fetchEventDetails);
    _resolutionInFlight = run;
    return run.whenComplete(() {
      if (identical(_resolutionInFlight, run)) _resolutionInFlight = null;
    });
  }

  Future<int> _resolvePending({
    DateTime? now,
    Future<List<dynamic>> Function(DateTime)? fetchByDate,
    required bool includeEventDetails,
    Future<List<dynamic>> Function(List<int>)? fetchEventDetails,
  }) async {
    final clock = (now ?? DateTime.now()).toUtc();
    final records = await read();
    final dates = <DateTime, Set<int>>{};
    final eventIds = <int>{};
    final eventLeagues = <int, int>{};
    final kickoffs = <int, DateTime>{};
    for (final r in records) {
      if (r.correct != null ||
          clock.difference(r.kickoff) < const Duration(hours: 4)) continue;
      if (r.version == GoalVdLineExtraObservation.eventVersion) {
        if (!includeEventDetails) continue;
        eventIds.add(r.fixtureId);
        eventLeagues[r.fixtureId] = r.leagueId;
      }
      final day = GoalVdLineRomeDayWindow.dates(
        now: r.kickoff, windowDays: 1).first;
      (dates[day] ??= <int>{}).add(r.fixtureId);
      kickoffs[r.fixtureId] = r.kickoff;
    }
    final fetch = fetchByDate ?? FootballApiService().getMatchesByDate;
    final outcomes = <int, GoalVdLineVerifiedExtraOutcome>{};
    final timelines = <int, GoalVdLineVerifiedGoalTimeline>{};
    final sorted = dates.keys.toList()..sort();
    if (sorted.isEmpty) return 0;
    final prefs = await SharedPreferences.getInstance();
    final cursor = DateTime.tryParse(prefs.getString(_cursorKey) ?? '');
    final nextIndex = cursor == null
        ? 0 : sorted.indexWhere((day) => day.isAfter(cursor));
    final start = nextIndex < 0 ? 0 : nextIndex;
    final selectedDays = [
      ...sorted.skip(start), ...sorted.take(start),
    ].take(_daysPerRefresh).toList(growable: false);
    const resolver = GoalVdLineExtraMarketResultService();
    // Bound a refresh; no request for days without due observations.
    for (final day in selectedDays) {
      List<dynamic> fixtures;
      try {
        fixtures = await fetch(day).timeout(const Duration(seconds: 20));
      } catch (_) {
        continue;
      }
      final seen = <int>{};
      for (final raw in fixtures) {
        if (raw is! Map || raw['fixture'] is! Map) continue;
        final id = raw['fixture']['id'];
        if (id is! int || !dates[day]!.contains(id)) continue;
        if (!seen.add(id)) {
          outcomes.remove(id);
          continue;
        }
        final kickoff = DateTime.tryParse(raw['fixture']['date']?.toString() ?? '')?.toUtc();
        if (kickoff == null || kickoff != kickoffs[id]) continue;
        final outcome = resolver.fromApiFixture(Map<String, dynamic>.from(raw));
        if (outcome != null) outcomes[id] = outcome;
      }
    }
    if (includeEventDetails && eventIds.isNotEmpty) {
      // Only explicit refresh requests event details, at most 20 fixtures.
      final due = eventIds.where(outcomes.containsKey).toList()..sort();
      final eventCursor = prefs.getInt(_eventCursorKey);
      final index = eventCursor == null ? 0 : due.indexWhere((id) => id > eventCursor);
      final eventStart = index < 0 ? 0 : index;
      final ids = [...due.skip(eventStart), ...due.take(eventStart)].take(20).toList();
      if (ids.isNotEmpty) {
        try {
          final fetchEvents = fetchEventDetails ?? FootballApiService().getFixtureDetailsByIds;
          final details = await fetchEvents(ids)
              .timeout(const Duration(seconds: 20));
          final seen = <int>{};
          for (final raw in details) {
            if (raw is! Map || raw['fixture'] is! Map) continue;
            final id = raw['fixture']['id'];
            if (id is! int || !ids.contains(id)) continue;
            if (!seen.add(id)) { timelines.remove(id); continue; }
            final league = raw['league'];
            if (league is! Map || league['id'] != eventLeagues[id]) continue;
            final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(
              Map<String, dynamic>.from(raw), expectedFixtureId: id,
              expectedKickoff: kickoffs[id]!);
            if (timeline != null) timelines[id] = timeline;
          }
        } catch (_) {
          // Missing timeline stays pending, never settle from FT alone.
        }
        await prefs.setInt(_eventCursorKey, ids.last);
      }
    }
    return _serial(() async {
      final prefs = await SharedPreferences.getInstance();
      final current = _decode(prefs);
      var changed = 0;
      final updated = <GoalVdLineExtraObservation>[];
      for (final r in current) {
        final outcome = outcomes[r.fixtureId];
        if (r.correct != null || outcome == null ||
            clock.difference(r.kickoff) < const Duration(hours: 4)) {
          updated.add(r);
          continue;
        }
        if (r.version == GoalVdLineExtraObservation.eventVersion) {
          final timeline = timelines[r.fixtureId];
          final hit = timeline?.evaluate(r.market);
          if (timeline == null || hit == null) { updated.add(r); continue; }
          final resolved = r.resolve(hit, clock, outcome, timeline: timeline);
          if (!resolved.valid) { updated.add(r); continue; }
          updated.add(resolved);
          changed++;
          continue;
        }
        final result = resolver.evaluate(market: r.market, verified: outcome);
        if (result == GoalVdLineExtraSettlement.unsupported) {
          updated.add(r);
          continue;
        }
        if (r.kickoff != kickoffs[r.fixtureId]) {
          updated.add(r);
          continue;
        }
        updated.add(r.resolve(result == GoalVdLineExtraSettlement.correct, clock, outcome));
        changed++;
      }
      if (changed > 0) await _save(prefs, updated);
      // Advance after attempted dates even when the provider has no results.
      // Keep old pending records; a future round will try them again.
      await prefs.setString(_cursorKey, selectedDays.last.toIso8601String());
      return changed;
    });
  }
}
