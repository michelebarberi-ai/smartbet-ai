import 'dart:convert';

import 'package:http/http.dart' as http;
import 'api_rate_limiter.dart';
import 'goalvdline_b92_fixture_evidence.dart';
import 'goalvdline_brain_memory.dart';
import 'goalvdline_daily_simulator_memory.dart';

class FootballApiService {
  static const String _backendUrl = 'https://smartbet-ai-y6gw.onrender.com';

  /// One bounded request for finished fixture details including events.
  /// Callers must validate each fixture, kickoff, teams and scores.
  Future<List<dynamic>> getFixtureDetailsByIds(List<int> fixtureIds, {
    bool observeResearch = true,
  }) async {
    final ids = fixtureIds.toSet().toList();
    if (ids.isEmpty) return const [];
    if (ids.length > 20 || ids.any((id) => id <= 0)) {
      throw ArgumentError('Invalid fixture detail batch');
    }
    final uri = Uri.parse('$_backendUrl/football/api/fixtures')
        .replace(queryParameters: {'ids': ids.join('-'), 'timezone': 'Europe/Rome'});
    if (ApiRateLimiter.isCoolingDown) throw StateError('Provider in pausa');
    await ApiRateLimiter.wait();
    if (ApiRateLimiter.isCoolingDown) throw StateError('Provider in pausa');
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    ApiRateLimiter.noteProviderResponse(statusCode: response.statusCode,
      body: response.body, retryAfter: response.headers['retry-after']);
    if (response.statusCode != 200) {
      throw StateError('Fixture detail request failed');
    }
    final data = jsonDecode(response.body);
    if (data is! Map || data['response'] is! List) {
      throw StateError('Invalid fixture detail response');
    }
    final errors = data['errors'];
    if ((errors is Map && errors.isNotEmpty) ||
        (errors is List && errors.isNotEmpty)) {
      throw StateError('Provider fixture detail error');
    }
    final rows = List<dynamic>.from(data['response'] as List);
    if (observeResearch) await _observeResearch(rows);
    return rows;
  }

  /// Explicit historical research, using the existing proxy and quota.
  /// A season is selected by the user; no automatic background backfill.
  Future<List<dynamic>> getFinishedLeagueFixtures({
    required int leagueId, required int season,
    bool observeResearch = true,
  }) async {
    if (leagueId <= 0 || season < 2000 || season > DateTime.now().year) {
      throw ArgumentError('Invalid league history selection');
    }
    if (ApiRateLimiter.isCoolingDown) throw StateError('Provider in pausa');
    await ApiRateLimiter.wait();
    if (ApiRateLimiter.isCoolingDown) throw StateError('Provider in pausa');
    final uri = Uri.parse('$_backendUrl/football/api/fixtures').replace(
      queryParameters: {'league': '$leagueId', 'season': '$season',
        'status': 'FT', 'timezone': 'Europe/Rome'},
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    ApiRateLimiter.noteProviderResponse(statusCode: response.statusCode,
      body: response.body, retryAfter: response.headers['retry-after']);
    if (response.statusCode != 200) throw StateError('Storico non disponibile');
    final data = jsonDecode(response.body);
    if (data is! Map || data['response'] is! List) throw StateError('Risposta storico non valida');
    final errors = data['errors'];
    if ((errors is Map && errors.isNotEmpty) || (errors is List && errors.isNotEmpty)) {
      throw StateError('Provider storico non disponibile');
    }
    final rows = List<dynamic>.from(data['response'] as List);
    if (observeResearch) await _observeResearch(rows);
    return rows;
  }

  Future<List<dynamic>> getNextMatches() async {
    final now = DateTime.now();

    return getMatchesByDate(now);
  }

  Future<List<dynamic>> getMatchesByDate(DateTime selectedDate) async {
    final date =
        '${selectedDate.year.toString().padLeft(4, '0')}-'
        '${selectedDate.month.toString().padLeft(2, '0')}-'
        '${selectedDate.day.toString().padLeft(2, '0')}';

    final uri = Uri.parse(
      '$_backendUrl/football/fixtures',
    ).replace(queryParameters: {'date': date, 'timezone': 'Europe/Rome'});

    print('');
    print('========================================');
    print('SMARTBET - PARTITE VIA BACKEND');
    print('DATA: $date');
    print('URL: $uri');
    print('========================================');

    final response = await http.get(uri);

    print('STATUS BACKEND: ${response.statusCode}');

    print(
      'CACHE BACKEND: '
      '${response.headers['x-smartbet-cache'] ?? 'N/D'}',
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Errore backend ${response.statusCode}\n'
        '${response.body}',
      );
    }

    final data = jsonDecode(response.body);

    if (data is! Map<String, dynamic>) {
      throw Exception('Risposta backend fixtures non valida.');
    }

    final errors = data['errors'];

    if (errors is Map && errors.isNotEmpty) {
      throw Exception('Errore API-Football: $errors');
    }

    final fixtures = (data['response'] as List<dynamic>?) ?? <dynamic>[];

    print(
      'PARTITE RESTITUITE: '
      '${fixtures.length}',
    );

    print('========================================');

    await _observeResearch(fixtures);
    return fixtures;
  }

  // Reuse received data; no new API calls. Research failures do not break feed.
  Future<void> _observeResearch(List<dynamic> rows) async {
    final now = DateTime.now().toUtc();
    try {
      final outcomes = await B92FixtureEvidenceCache.instance.observe(rows, observedAt: now);
      if (outcomes.isNotEmpty) {
        await BrainMemoryStore.instance.settleBundle(outcomes, observedAt: now);
      }
    } catch (_) {
      // Research is isolated from the operational calendar and resolver.
    }
    try {
      // The B93 cohort is independent: reuse any already-received FT feed.
      await DailySimulatorMemory.instance.observeRows(rows, observedAt: now);
    } catch (_) {
      // Daily memory failures must not break the existing feed or B92 ledger.
    }
  }
}
