import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

/// Research ledger. A versioned forecast is immutable and never inferred
/// from another engine. The caller must supply genuine pre-match evidence.
class BrainForecast {
  final SmartBetAnalysisEngine engine;
  final int fixtureId;
  final String modelVersion, parameterVersion, market, country, league;
  final DateTime kickoff, recordedAt, inputsKnownAt;
  final double probability;
  final List<String> contextFacts;
  final String? reviewStatus;

  BrainForecast({
    required this.engine, required this.fixtureId,
    required this.modelVersion, required this.parameterVersion,
    required String market, required this.country, required this.league,
    required this.kickoff, required this.recordedAt,
    required this.inputsKnownAt, required this.probability,
    List<String> contextFacts = const [],
    this.reviewStatus,
  }) : market = normalizeAnalysisMarket(market),
       contextFacts = List.unmodifiable(contextFacts) {
    if (fixtureId <= 0 || modelVersion.trim().isEmpty ||
        parameterVersion.trim().isEmpty || country.trim().isEmpty ||
        league.trim().isEmpty || !supports(this.market) ||
        !recordedAt.isBefore(kickoff) || inputsKnownAt.isAfter(recordedAt) ||
        !probability.isFinite || probability < 0 || probability > 1 ||
        (reviewStatus != null && (engine != SmartBetAnalysisEngine.metaAi ||
          !const {'insufficientSources','insufficientHistory','divergent','correlated','research'}.contains(reviewStatus))) ||
        contextFacts.length > 18 || contextFacts.any((s) => s.isEmpty || s.length > 500)) {
      throw ArgumentError('Invalid pre-match forecast');
    }
  }

  /// Conservative binary full-time markets only. No push/partial settlement.
  static bool supports(String market) =>
      const {'1', 'X', '2', '1X', 'X2', '12', 'GOAL', 'NO GOAL'}
          .contains(market) ||
      RegExp(r'^(OVER|UNDER) [0-9]+\.5$').hasMatch(market);

  String get key => jsonEncode([
    engine.name, fixtureId, market, modelVersion, parameterVersion,
  ]);

  Map<String, dynamic> toJson() => {
    'engine': engine.name, 'fixture': fixtureId, 'model': modelVersion,
    'parameters': parameterVersion, 'market': market, 'country': country,
    'league': league, 'kickoff': kickoff.toUtc().toIso8601String(),
    'recorded': recordedAt.toUtc().toIso8601String(),
    'inputsKnown': inputsKnownAt.toUtc().toIso8601String(),
    'probability': probability,
    if (contextFacts.isNotEmpty) 'contextFacts': contextFacts,
    if (reviewStatus != null) 'reviewStatus': reviewStatus,
  };

  factory BrainForecast.fromJson(Map<String, dynamic> j) => BrainForecast(
    engine: SmartBetAnalysisEngine.values.byName(j['engine'] as String),
    fixtureId: j['fixture'] as int, modelVersion: j['model'] as String,
    parameterVersion: j['parameters'] as String, market: j['market'] as String,
    country: j['country'] as String, league: j['league'] as String,
    kickoff: DateTime.parse(j['kickoff'] as String),
    recordedAt: DateTime.parse(j['recorded'] as String),
    inputsKnownAt: DateTime.parse(j['inputsKnown'] as String),
    probability: (j['probability'] as num).toDouble(),
    contextFacts: (j['contextFacts'] as List?)?.cast<String>() ?? const [],
    reviewStatus: j['reviewStatus'] as String?,
  );
}

/// Final score supplied by a verified-results adapter (not a prediction).
/// This ledger validates shape and timing, not the external provider itself.
class BrainOutcome {
  final int fixtureId, homeGoals, awayGoals;
  final DateTime kickoff, knownAt;
  final String source;

  BrainOutcome({required this.fixtureId, required this.homeGoals,
    required this.awayGoals, required this.kickoff, required this.knownAt,
    required this.source}) {
    if (fixtureId <= 0 || homeGoals < 0 || awayGoals < 0 ||
        !knownAt.isAfter(kickoff) || source.trim().isEmpty) {
      throw ArgumentError('Invalid final result');
    }
  }

  Map<String, dynamic> toJson() => {
    'fixture': fixtureId, 'home': homeGoals, 'away': awayGoals,
    'kickoff': kickoff.toUtc().toIso8601String(),
    'known': knownAt.toUtc().toIso8601String(), 'source': source,
  };

  factory BrainOutcome.fromJson(Map<String, dynamic> j) => BrainOutcome(
    fixtureId: j['fixture'] as int, homeGoals: j['home'] as int,
    awayGoals: j['away'] as int, kickoff: DateTime.parse(j['kickoff'] as String),
    knownAt: DateTime.parse(j['known'] as String), source: j['source'] as String,
  );
}

class BrainExperience {
  final BrainForecast forecast;
  final BrainOutcome outcome;
  final bool occurred;
  const BrainExperience(this.forecast, this.outcome, this.occurred);

  /// Signed probability error; not proof of a causal model weakness.
  double get residual => (occurred ? 1.0 : 0.0) - forecast.probability;
  double get brier => residual * residual;
}

/// Local research memory, deliberately separate from live learning settings.
/// Serializes writes within this isolate, does not overwrite past forecasts.
/// Conflicting scores quarantine the fixture rather than silently relabeling it.
class BrainMemoryStore {
  BrainMemoryStore._();
  static final instance = BrainMemoryStore._();
  static const storageKey = 'goalvdline_b92_brain_memory_v1';
  static const maxForecasts = 30000;
  Future<void> _tail = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final work = _tail.then((_) => action());
    _tail = work.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return work;
  }

  _MemoryData _read(SharedPreferences prefs) {
    final raw = prefs.getString(storageKey);
    if (raw == null) return _MemoryData();
    final json = jsonDecode(raw) as Map<String, dynamic>;
    if (json['schema'] != 1) throw StateError('Unknown memory schema');
    final data = _MemoryData();
    for (final raw in json['forecasts'] as List) {
      final f = BrainForecast.fromJson(Map<String, dynamic>.from(raw as Map));
      if (data.forecasts.containsKey(f.key)) {
        throw StateError('Duplicate stored forecast');
      }
      data.forecasts[f.key] = f;
    }
    for (final raw in json['outcomes'] as List) {
      final o = BrainOutcome.fromJson(Map<String, dynamic>.from(raw as Map));
      if (data.outcomes.containsKey(o.fixtureId)) {
        throw StateError('Duplicate stored result');
      }
      data.outcomes[o.fixtureId] = o;
    }
    data.quarantined.addAll((json['quarantined'] as List).cast<int>());
    return data;
  }

  Future<void> _save(SharedPreferences prefs, _MemoryData data) async {
    final ok = await prefs.setString(storageKey, jsonEncode({
      'schema': 1,
      'forecasts': data.forecasts.values.map((f) => f.toJson()).toList(),
      'outcomes': data.outcomes.values.map((o) => o.toJson()).toList(),
      'quarantined': data.quarantined.toList(),
    }));
    if (!ok) throw StateError('Memory write failed');
  }

  /// Returns false for an existing versioned key. First capture always wins.
  /// observedAt defaults to the device clock; tests may inject a fixed clock.
  Future<bool> capture(BrainForecast forecast, {DateTime? observedAt}) =>
      _serial(() async {
    final now = observedAt ?? DateTime.now();
    if (forecast.recordedAt.isAfter(now) || !now.isBefore(forecast.kickoff)) {
      throw ArgumentError('Capture must actually precede kickoff');
    }
    final prefs = await SharedPreferences.getInstance();
    final data = _read(prefs);
    if (data.forecasts.containsKey(forecast.key)) return false;
    if (data.forecasts.length >= maxForecasts) {
      throw StateError('Memory capacity reached; export required');
    }
    data.forecasts[forecast.key] = forecast;
    await _save(prefs, data);
    return true;
  });

  /// No backdating of corrections. A conflicting score/kickoff is excluded
  /// from subsequent research until a separate reviewed reconciliation exists.
  Future<bool> settle(BrainOutcome outcome, {DateTime? observedAt}) =>
      _serial(() async {
    if (outcome.knownAt.isAfter(observedAt ?? DateTime.now())) {
      throw ArgumentError('Result not yet known');
    }
    final prefs = await SharedPreferences.getInstance();
    final data = _read(prefs);
    if (!data.forecasts.values.any((f) => f.fixtureId == outcome.fixtureId)) {
      return false;
    }
    if (data.quarantined.contains(outcome.fixtureId)) return false;
    final old = data.outcomes[outcome.fixtureId];
    if (old != null) {
      if (old.kickoff != outcome.kickoff ||
          old.homeGoals != outcome.homeGoals ||
          old.awayGoals != outcome.awayGoals) {
        data.quarantined.add(outcome.fixtureId);
        await _save(prefs, data);
      }
      return false;
    }
    if (data.forecasts.values.any((f) =>
        f.fixtureId == outcome.fixtureId && f.kickoff != outcome.kickoff)) {
      data.quarantined.add(outcome.fixtureId);
      await _save(prefs, data);
      return false;
    }
    data.outcomes[outcome.fixtureId] = outcome;
    await _save(prefs, data);
    return true;
  });

  /// Separate memory for each engine AND model/parameter version. Only
  /// outcomes strictly known before the requested cutoff can be used.
  Future<List<BrainExperience>> experiences({
    required SmartBetAnalysisEngine engine, required String modelVersion,
    required String parameterVersion, required DateTime asOf,
  }) => _serial(() async {
    final data = _read(await SharedPreferences.getInstance());
    final rows = <BrainExperience>[];
    for (final f in data.forecasts.values) {
      if (f.engine != engine || f.modelVersion != modelVersion ||
          f.parameterVersion != parameterVersion ||
          data.quarantined.contains(f.fixtureId)) continue;
      final o = data.outcomes[f.fixtureId];
      if (o == null || o.kickoff != f.kickoff ||
          !o.knownAt.isBefore(asOf)) continue;
      final result = SmartBetAnalysisMarketSettlement.evaluate(
        market: f.market, homeGoals: o.homeGoals, awayGoals: o.awayGoals);
      if (result == SmartBetAnalysisSettlement.unsupported) continue;
      rows.add(BrainExperience(f, o, result == SmartBetAnalysisSettlement.correct));
    }
    rows.sort((a, b) => a.forecast.recordedAt.compareTo(b.forecast.recordedAt));
    return List<BrainExperience>.unmodifiable(rows);
  });

  /// One atomic append for a pre-match research run. Never overwrites the
  /// original versioned forecasts and never partially writes a full bundle.
  Future<int> captureBundle(List<BrainForecast> forecasts, {
    DateTime? observedAt,
  }) => _serial(() async {
    if (forecasts.isEmpty) return 0;
    final now = observedAt ?? DateTime.now();
    if (forecasts.any((f) =>
        f.recordedAt.isAfter(now) || !now.isBefore(f.kickoff))) {
      throw ArgumentError('Capture must actually precede kickoff');
    }
    final prefs = await SharedPreferences.getInstance();
    final data = _read(prefs);
    final before = data.forecasts.length;
    for (final f in forecasts) {
      data.forecasts.putIfAbsent(f.key, () => f);
    }
    if (data.forecasts.length > maxForecasts) {
      throw StateError('Memory capacity reached; export required');
    }
    final added = data.forecasts.length - before;
    if (added > 0) await _save(prefs, data);
    return added;
  });

  /// Read immutable original forecasts, not values recomputed on retry.
  Future<List<BrainForecast>> forecastsForFixture(int fixtureId, {
    required DateTime asOf,
  }) => _serial(() async {
    final data = _read(await SharedPreferences.getInstance());
    if (data.quarantined.contains(fixtureId)) return const <BrainForecast>[];
    return List<BrainForecast>.unmodifiable(data.forecasts.values.where((f) =>
      f.fixtureId == fixtureId && !f.recordedAt.isAfter(asOf)));
  });

  /// Batch outcomes from a feed that has already been requested by the app.
  /// Only fixtures with captured forecasts are written; conflicts quarantine.
  Future<int> settleBundle(List<BrainOutcome> outcomes, {
    DateTime? observedAt,
  }) => _serial(() async {
    if (outcomes.isEmpty) return 0;
    final now = observedAt ?? DateTime.now();
    if (outcomes.any((o) => o.knownAt.isAfter(now))) {
      throw ArgumentError('Result not yet known');
    }
    final prefs = await SharedPreferences.getInstance();
    final data = _read(prefs);
    final kickoffs = <int, Set<DateTime>>{};
    for (final f in data.forecasts.values) {
      (kickoffs[f.fixtureId] ??= <DateTime>{}).add(f.kickoff);
    }
    var changed = false;
    var added = 0;
    for (final o in outcomes) {
      final times = kickoffs[o.fixtureId];
      if (times == null || data.quarantined.contains(o.fixtureId)) continue;
      final old = data.outcomes[o.fixtureId];
      if (times.length != 1 || !times.contains(o.kickoff) ||
          (old != null && (old.kickoff != o.kickoff ||
            old.homeGoals != o.homeGoals || old.awayGoals != o.awayGoals))) {
        changed = data.quarantined.add(o.fixtureId) || changed;
        continue;
      }
      if (old == null) {
        data.outcomes[o.fixtureId] = o;
        changed = true;
        added++;
      }
    }
    if (changed) await _save(prefs, data);
    return added;
  });

  /// Read-only current archive inventory. Metrics are never mixed across
  /// versions or market/competition segments. Quarantine is current state,
  /// not a reconstruction of past quarantine decisions.
  Future<List<BrainMemorySegment>> inventory({required DateTime asOf}) =>
      _serial(() async {
    final data = _read(await SharedPreferences.getInstance());
    final groups = <(SmartBetAnalysisEngine, String, String, String, String, String),
        _SegmentTotals>{};
    for (final f in data.forecasts.values) {
      if (f.recordedAt.isAfter(asOf)) continue;
      final key = (f.engine, f.modelVersion, f.parameterVersion,
        f.country, f.league, f.market);
      final total = groups.putIfAbsent(key, () => _SegmentTotals());
      total.recorded++;
      if (f.contextFacts.isNotEmpty) total.withContext++;
      if (f.reviewStatus != null && f.reviewStatus != 'research') total.abstained++;
      if (data.quarantined.contains(f.fixtureId)) {
        total.excluded++;
        continue;
      }
      final o = data.outcomes[f.fixtureId];
      if (o == null || !o.knownAt.isBefore(asOf)) {
        total.pending++;
        continue;
      }
      if (o.kickoff != f.kickoff) {
        total.excluded++;
        continue;
      }
      final result = SmartBetAnalysisMarketSettlement.evaluate(
        market: f.market, homeGoals: o.homeGoals, awayGoals: o.awayGoals);
      if (result == SmartBetAnalysisSettlement.unsupported) {
        total.excluded++;
        continue;
      }
      final hit = result == SmartBetAnalysisSettlement.correct;
      final exp = BrainExperience(f, o, hit);
      total.resolved++;
      if (hit) total.occurred++;
      total.brier += exp.brier;
      total.residual += exp.residual;
      total.days.add(f.kickoff.toUtc().toIso8601String().substring(0, 10));
    }
    final rows = groups.entries.map((entry) {
      final k = entry.key, t = entry.value;
      return BrainMemorySegment(engine: k.$1, modelVersion: k.$2,
        parameterVersion: k.$3, country: k.$4, league: k.$5, market: k.$6,
        recorded: t.recorded, resolved: t.resolved, pending: t.pending,
        withContext: t.withContext, abstained: t.abstained,
        excluded: t.excluded, occurred: t.occurred, distinctDays: t.days.length,
        brier: t.resolved == 0 ? null : t.brier / t.resolved,
        residual: t.resolved == 0 ? null : t.residual / t.resolved);
    }).toList()..sort((a, b) {
      final count = b.recorded.compareTo(a.recorded);
      return count != 0 ? count : a.label.compareTo(b.label);
    });
    return List<BrainMemorySegment>.unmodifiable(rows);
  });

}

class BrainMemorySegment {
  final SmartBetAnalysisEngine engine;
  final String modelVersion, parameterVersion, country, league, market;
  final int recorded, resolved, pending, excluded, occurred, distinctDays, withContext, abstained;
  final double? brier, residual;
  const BrainMemorySegment({required this.engine, required this.modelVersion,
    required this.parameterVersion, required this.country, required this.league,
    required this.market, required this.recorded, required this.resolved,
    required this.pending, required this.excluded, required this.occurred,
    required this.distinctDays, required this.brier, required this.residual,
    this.withContext = 0, this.abstained = 0});
  String get label => '${engine.name} | $modelVersion | $parameterVersion | '
    '$country | $league | $market';
}

class _SegmentTotals {
  int recorded = 0, resolved = 0, pending = 0, excluded = 0, occurred = 0, withContext = 0, abstained = 0;
  double brier = 0, residual = 0;
  final days = <String>{};
}

class _MemoryData {
  final forecasts = <String, BrainForecast>{};
  final outcomes = <int, BrainOutcome>{};
  final quarantined = <int>{};
}
