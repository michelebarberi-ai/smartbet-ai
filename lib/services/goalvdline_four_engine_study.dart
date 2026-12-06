import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/match_model.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

class GoalVdLineFourEngineSnapshot {
  final int fixtureId;
  final String country, league, market;
  final DateTime kickoff, recordedAt;
  // Order: native SmartBet, native Diego, dependent simulator, Meta.
  final List<double> probabilities;
  final String simulatorSource;
  const GoalVdLineFourEngineSnapshot({
    required this.fixtureId, required this.country, required this.league,
    required this.market, required this.kickoff, required this.recordedAt,
    required this.probabilities, required this.simulatorSource,
  });
  String get key => '$fixtureId|$market';
  bool get valid => fixtureId > 0 && country.trim().isNotEmpty &&
      league.trim().isNotEmpty && market.isNotEmpty &&
      recordedAt.isBefore(kickoff) && probabilities.length == 4 &&
      probabilities.every((p) => p.isFinite && p >= 0 && p <= 1) &&
      const {'smartBet', 'diego'}.contains(simulatorSource) &&
      SmartBetAnalysisMarketSettlement.evaluate(
        market: market, homeGoals: 0, awayGoals: 0) !=
          SmartBetAnalysisSettlement.unsupported;
  Map<String, dynamic> toJson() => {
    'fixture': fixtureId, 'country': country, 'league': league, 'market': market,
    'kickoff': kickoff.toUtc().toIso8601String(),
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'p': probabilities, 'simulatorSource': simulatorSource,
  };
  factory GoalVdLineFourEngineSnapshot.fromJson(Map<String, dynamic> j) =>
      GoalVdLineFourEngineSnapshot(
        fixtureId: j['fixture'] as int, country: j['country'] as String,
        league: j['league'] as String, market: j['market'] as String,
        kickoff: DateTime.parse(j['kickoff'] as String).toUtc(),
        recordedAt: DateTime.parse(j['recordedAt'] as String).toUtc(),
        probabilities: List<double>.unmodifiable(
          (j['p'] as List).map((v) => (v as num).toDouble())),
        simulatorSource: j['simulatorSource'] as String,
      );
}

class GoalVdLineFourEngineObservation {
  final GoalVdLineFourEngineSnapshot snapshot;
  final bool hit;
  final DateTime knownAt;
  const GoalVdLineFourEngineObservation(this.snapshot,this.hit,this.knownAt);
}

class GoalVdLineFourEngineSegment {
  final String country, league, market;
  final int fixtures, days, hits;
  final List<double> brier, meanProbability;
  const GoalVdLineFourEngineSegment({
    required this.country, required this.league, required this.market,
    required this.fixtures, required this.days, required this.hits,
    required this.brier, required this.meanProbability,
  });
  bool get researchSample => fixtures >= 30 && days >= 10;
  double get observedFrequency => hits / fixtures;
}

class GoalVdLineFourEngineStudy {
  GoalVdLineFourEngineStudy();
  static final instance = GoalVdLineFourEngineStudy();
  static const storageKey = 'goalvdline_b84_four_engine_native_study_v1';
  Future<void> _tail = Future<void>.value();

  List<GoalVdLineFourEngineSnapshot> _decode(SharedPreferences prefs) {
    final raw = prefs.getString(storageKey);
    if (raw == null) return [];
    final data = jsonDecode(raw) as List;
    final seen = <String>{};
    return data.map((item) {
      final s = GoalVdLineFourEngineSnapshot.fromJson(Map<String, dynamic>.from(item as Map));
      if (!s.valid || !seen.add(s.key)) throw StateError('Archivio confronto non valido');
      return s;
    }).toList();
  }

  Future<List<GoalVdLineFourEngineSnapshot>> read() async {
    await _tail;
    return List.unmodifiable(_decode(await SharedPreferences.getInstance()));
  }

  Future<void> capture({
    required MatchModel match, required DateTime recordedAt,
    required Map<String, List<double>> markets, required Map<String, String> provenance,
  }) {
    final work = _tail.then((_) async {
      final kickoff = DateTime.tryParse(match.date)?.toUtc();
      if (kickoff == null || !recordedAt.isBefore(kickoff)) return;
      final prefs = await SharedPreferences.getInstance();
      final records = {for (final s in _decode(prefs)) s.key: s};
      final before = records.length;
      for (final entry in markets.entries) {
        final s = GoalVdLineFourEngineSnapshot(
          fixtureId: match.fixtureId, country: match.country, league: match.league,
          market: entry.key, kickoff: kickoff, recordedAt: recordedAt.toUtc(),
          probabilities: List.unmodifiable(entry.value),
          simulatorSource: provenance[entry.key] ?? '',
        );
        if (s.valid) records.putIfAbsent(s.key, () => s);
      }
      if (records.length > 30000) throw StateError('Archivio confronto pieno');
      if (records.length != before && !await prefs.setString(
        storageKey, jsonEncode(records.values.map((s) => s.toJson()).toList()))) {
        throw StateError('Archivio confronto non salvato');
      }
    });
    _tail = work.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return work;
  }

  /// Join only verified outcomes already known at cutoff. No network, no
  /// changes to the existing learning history or qualification flags.
  List<GoalVdLineFourEngineObservation> matched({
    required Iterable<GoalVdLineFourEngineSnapshot> snapshots,
    required Iterable<SmartBetAnalysisRecord> outcomes,
    required DateTime asOf,
  }) {
    final scores = <int, SmartBetAnalysisRecord>{};
    final conflicts = <int>{};
    for (final r in outcomes) {
      final h = r.actualHomeGoals, a = r.actualAwayGoals;
      final known = r.outcomeKnownBy;
      if (!r.prospectiveEligible || h == null || a == null || h < 0 || a < 0 ||
          known == null || !known.isAfter(r.matchDate) || known.isAfter(asOf) ||
          r.asianSettlement != null ||
          !r.firstSeenAt.isBefore(r.matchDate)) continue;
      final result = SmartBetAnalysisMarketSettlement.evaluate(
        market: r.market, homeGoals: h, awayGoals: a);
      if (!((r.status == SmartBetAnalysisStatus.correct &&
              result == SmartBetAnalysisSettlement.correct) ||
            (r.status == SmartBetAnalysisStatus.wrong &&
              result == SmartBetAnalysisSettlement.wrong))) continue;
      final old = scores[r.fixtureId];
      if (old != null && (old.actualHomeGoals != h || old.actualAwayGoals != a ||
          old.matchDate != r.matchDate || old.league != r.league ||
          old.country != r.country)) conflicts.add(r.fixtureId);
      scores.putIfAbsent(r.fixtureId, () => r);
    }
    final observations = <GoalVdLineFourEngineObservation>[];
    final seen = <String>{};
    for (final s in snapshots) {
      final r = scores[s.fixtureId];
      if (!s.valid || r == null || conflicts.contains(s.fixtureId) ||
          s.kickoff != r.matchDate || s.country.trim() != r.country.trim() ||
          s.league.trim() != r.league.trim() || !seen.add(s.key)) continue;
      final hit = SmartBetAnalysisMarketSettlement.evaluate(
        market: s.market, homeGoals: r.actualHomeGoals!, awayGoals: r.actualAwayGoals!);
      if (hit == SmartBetAnalysisSettlement.unsupported) continue;
      observations.add(GoalVdLineFourEngineObservation(s,
        hit == SmartBetAnalysisSettlement.correct,r.outcomeKnownBy!));
    }
    return observations;
  }

  List<GoalVdLineFourEngineSegment> evaluate({
    required Iterable<GoalVdLineFourEngineSnapshot> snapshots,
    required Iterable<SmartBetAnalysisRecord> outcomes,
    required DateTime asOf,
  }) {
    final groups = <(String, String, String), List<(GoalVdLineFourEngineSnapshot, bool)>>{};
    for (final row in matched(snapshots:snapshots,outcomes:outcomes,asOf:asOf)) {
      final s=row.snapshot;
      (groups[(s.country,s.league,s.market)] ??= []).add((s,row.hit));
    }
    final reports = <GoalVdLineFourEngineSegment>[];
    for (final e in groups.entries) {
      final rows = e.value;
      final brier = List<double>.filled(4, 0), mean = List<double>.filled(4, 0);
      var hits = 0;
      final days = <String>{};
      for (final row in rows) {
        if (row.$2) hits++;
        days.add(row.$1.kickoff.toUtc().toIso8601String().substring(0, 10));
        for (var i = 0; i < 4; i++) {
          final p = row.$1.probabilities[i], d = p - (row.$2 ? 1 : 0);
          brier[i] += d*d; mean[i] += p;
        }
      }
      reports.add(GoalVdLineFourEngineSegment(
        country: e.key.$1, league: e.key.$2, market: e.key.$3,
        fixtures: rows.length, days: days.length, hits: hits,
        brier: brier.map((v) => v / rows.length).toList(),
        meanProbability: mean.map((v) => v / rows.length).toList(),
      ));
    }
    reports.sort((a,b) => b.fixtures.compareTo(a.fixtures));
    return reports;
  }
}
