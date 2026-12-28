import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'goalvdline_quote_policy.dart';

/// Separate from the research distributions. No team names, credentials
/// or remote synchronization. The first valid price is never backdated.
class GoalVdLineQuotedPick {
  const GoalVdLineQuotedPick({
    required this.fixtureId,
    required this.engine,
    required this.market,
    required this.captured,
    required this.kickoff,
    required this.source,
    required this.probability,
    required this.original,
    required this.odd,
    this.bookmaker,
  });

  final int fixtureId;
  final String engine, market, source;
  final String? bookmaker;
  final DateTime captured, kickoff;
  final double probability, original, odd;
  String get key => '$fixtureId|$engine';
  bool get valid =>
      fixtureId > 0 &&
      captured.isBefore(kickoff) &&
      engine.isNotEmpty &&
      market.trim().isNotEmpty &&
      market != 'N/D' &&
      probability.isFinite &&
      probability > 0 &&
      probability <= 1 &&
      original.isFinite &&
      original > 0 &&
      original <= 1 &&
      GoalVdLineQuotePolicy.isPlayable(odd);

  Map<String, dynamic> toJson() => {
    'version': 1,
    'fixtureId': fixtureId,
    'engine': engine,
    'source': source,
    'market': market,
    'capturedAt': captured.toUtc().toIso8601String(),
    'kickoffAt': kickoff.toUtc().toIso8601String(),
    'originalProbability': original,
    'displayedProbability': probability,
    'quotedOdd': odd,
    if (bookmaker != null) 'bookmaker': bookmaker,
  };

  static GoalVdLineQuotedPick? decode(String encoded) {
    try {
      final j = jsonDecode(encoded);
      if (j['version'] != 1) return null;
      final pick = GoalVdLineQuotedPick(
        fixtureId: j['fixtureId'],
        engine: j['engine'],
        market: j['market'],
        source: j['source'],
        captured: DateTime.parse(j['capturedAt']),
        kickoff: DateTime.parse(j['kickoffAt']),
        bookmaker: j['bookmaker'],
        original: (j['originalProbability'] as num).toDouble(),
        probability: (j['displayedProbability'] as num).toDouble(),
        odd: (j['quotedOdd'] as num).toDouble(),
      );
      return pick.valid ? pick : null;
    } catch (_) {
      return null;
    }
  }
}

/// Serial writes prevent concurrent screens from replacing a first pick.
/// Bounded shards keep a save local to one small group of fixtures.
class GoalVdLineQuotedArchive {
  GoalVdLineQuotedArchive._();
  static final instance = GoalVdLineQuotedArchive._();
  static const _shards = 32;
  static const _limit = 192;
  static String _key(int index) => 'goalvdline_priced_v1_$index';
  Future<void>? _tail;

  Future<void> _queue(Future<void> Function(SharedPreferences) task) {
    final work = (_tail ?? Future<void>.value()).then(
      (_) async => task(await SharedPreferences.getInstance()),
    );
    final queued = work.catchError((Object _) {});
    _tail = queued;
    queued.whenComplete(() {
      if (identical(_tail, queued)) _tail = null;
    });
    return work;
  }

  Iterable<GoalVdLineQuotedPick> _read(SharedPreferences prefs, int i) =>
      (prefs.getStringList(_key(i)) ?? const <String>[])
          .map(GoalVdLineQuotedPick.decode)
          .whereType<GoalVdLineQuotedPick>();

  Future<void> save(List<GoalVdLineQuotedPick> rows) async {
    if (rows.isEmpty) return;
    final id = rows.first.fixtureId;
    if (rows.any((p) => p.fixtureId != id || !p.valid)) {
      throw ArgumentError('Invalid pre-match batch');
    }
    await _queue((prefs) async {
      final shard = id % _shards;
      final all = _read(prefs, shard).toList();
      final keys = all.map((p) => p.key).toSet();
      final before = all.length;
      for (final p in rows) {
        if (keys.add(p.key)) all.add(p);
      }
      if (before == all.length) return;
      all.sort((a, b) => b.captured.compareTo(a.captured));
      final payload = all
          .take(_limit)
          .map((p) => jsonEncode(p.toJson()))
          .toList();
      if (!await prefs.setStringList(_key(shard), payload)) {
        throw StateError('Cannot persist priced observations');
      }
    });
  }

  Future<List<GoalVdLineQuotedPick>> read() async {
    if (_tail != null) await _tail;
    final prefs = await SharedPreferences.getInstance();
    return [for (var i = 0; i < _shards; i++) ..._read(prefs, i)];
  }

  Future<void> clear() => _queue((prefs) async {
    for (var i = 0; i < _shards; i++) {
      if (prefs.containsKey(_key(i)) && !await prefs.remove(_key(i))) {
        throw StateError('Cannot clear priced observations');
      }
    }
  });
}
