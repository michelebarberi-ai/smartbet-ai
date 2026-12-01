import 'dart:convert';

import 'package:http/http.dart' as http;

class FootballApiService {
  static const String _backendUrl = 'https://smartbet-ai-y6gw.onrender.com';

  /// One bounded request for finished fixture details including events.
  /// Callers must validate each fixture, kickoff, teams and scores.
  Future<List<dynamic>> getFixtureDetailsByIds(List<int> fixtureIds) async {
    final ids = fixtureIds.toSet().toList();
    if (ids.isEmpty) return const [];
    if (ids.length > 20 || ids.any((id) => id <= 0)) {
      throw ArgumentError('Invalid fixture detail batch');
    }
    final uri = Uri.parse('$_backendUrl/football/api/fixtures')
        .replace(queryParameters: {'ids': ids.join('-'), 'timezone': 'Europe/Rome'});
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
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
    return List<dynamic>.from(data['response'] as List);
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

    return fixtures;
  }
}
