import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'api_rate_limiter.dart';
import 'goalvdline_b92_fixture_evidence.dart';

class HistoricalFixtureSample {
  final int fixtureId;
  final DateTime date;

  final int opponentId;
  final String opponentName;

  final bool isHome;

  final int goalsFor;
  final int goalsAgainst;

  final String result;
  final String round;

  const HistoricalFixtureSample({
    required this.fixtureId,
    required this.date,
    required this.opponentId,
    required this.opponentName,
    required this.isHome,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.result,
    required this.round,
  });
}

class HistoricalTeamData {
  final int originalTeamId;
  final String originalTeamName;

  final int season;
  final int leagueId;
  final String leagueName;

  final int matchesPlayed;
  final int wins;
  final int draws;
  final int losses;

  final int goalsFor;
  final int goalsAgainst;

  final int homeMatches;
  final int homeWins;
  final int homeDraws;
  final int homeLosses;

  final int awayMatches;
  final int awayWins;
  final int awayDraws;
  final int awayLosses;

  final List<HistoricalFixtureSample> fixtures;

  const HistoricalTeamData({
    required this.originalTeamId,
    required this.originalTeamName,
    required this.season,
    required this.leagueId,
    required this.leagueName,
    required this.matchesPlayed,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.homeMatches,
    required this.homeWins,
    required this.homeDraws,
    required this.homeLosses,
    required this.awayMatches,
    required this.awayWins,
    required this.awayDraws,
    required this.awayLosses,
    this.fixtures = const [],
  });

  double get winRate {
    if (matchesPlayed == 0) {
      return 0;
    }

    return wins / matchesPlayed;
  }

  double get drawRate {
    if (matchesPlayed == 0) {
      return 0;
    }

    return draws / matchesPlayed;
  }

  double get lossRate {
    if (matchesPlayed == 0) {
      return 0;
    }

    return losses / matchesPlayed;
  }

  double get goalsPerMatch {
    if (matchesPlayed == 0) {
      return 0;
    }

    return goalsFor / matchesPlayed;
  }

  double get concededPerMatch {
    if (matchesPlayed == 0) {
      return 0;
    }

    return goalsAgainst / matchesPlayed;
  }

  double get goalDifferencePerMatch {
    if (matchesPlayed == 0) {
      return 0;
    }

    return (goalsFor - goalsAgainst) / matchesPlayed;
  }

  double get homeWinRate {
    if (homeMatches == 0) {
      return 0;
    }

    return homeWins / homeMatches;
  }

  double get awayWinRate {
    if (awayMatches == 0) {
      return 0;
    }

    return awayWins / awayMatches;
  }
}

class HistoricalTeamService {
  final http.Client _client;

  HistoricalTeamService({http.Client? client})
    : _client = client ?? http.Client();

  // ============================================================
  // CACHE
  // ============================================================

  static final Map<String, HistoricalTeamData> _cache = {};
  // Do not cache provider failures or missing coverage for the whole app run.
  // Recheck after three minutes without hammering an unsupported feed.
  static final Map<String, DateTime> _negativeCache = {};
  static const Duration _negativeCacheDuration = Duration(minutes: 3);

  // ============================================================
  // STATI CONSIDERATI CONCLUSI
  // ============================================================

  static const Set<String> _finishedStatuses = {
    'FT',
    'AET',
    'PEN',
    'AWD',
    'WO',
  };

  // ============================================================
  // RECUPERO STORICO
  // ============================================================

  Future<HistoricalTeamData?> getHistoricalData({
    required int teamId,
    required String teamName,
    required int season,
    required int leagueId,
    required DateTime referenceDate,
    String leagueName = '',
  }) async {
    if (teamId <= 0 || season <= 0 || leagueId <= 0) {
      print(
        'SMARTBET HISTORICAL: '
        'parametri non validi',
      );

      return null;
    }

    final referenceKey = referenceDate.toUtc().toIso8601String();

    final cacheKey = '$teamId-$season-$leagueId-$referenceKey';

    final missedAt = _negativeCache[cacheKey];
    if (missedAt != null) {
      if (DateTime.now().toUtc().difference(missedAt) <
          _negativeCacheDuration) {
        return null;
      }
      _negativeCache.remove(cacheKey);
    }

    if (_cache.containsKey(cacheKey)) {
      print('');
      print('SMARTBET HISTORICAL CACHE HIT');
      print('Squadra: $teamName');
      print('Stagione: $season');

      return _cache[cacheKey];
    }

    print('');
    print('========================================');
    print('SMARTBET - HISTORICAL DATA');
    print('========================================');
    print('Squadra: $teamName');
    print('Team ID: $teamId');
    print('Stagione: $season');
    print('League ID: $leagueId');
    print('League: $leagueName');
    print('Data riferimento: ${referenceDate.toIso8601String()}');
    print('========================================');

    final uri = Uri.parse('${ApiConfig.baseUrl}/fixtures').replace(
      queryParameters: {
        'team': teamId.toString(),
        'season': season.toString(),
        'league': leagueId.toString(),
      },
    );

    try {
      // ========================================================
      // RATE LIMITER
      // ========================================================
      //
      // Tutte le richieste API-Football vengono distanziate
      // tramite il limiter condiviso.
      //
      // Questo evita picchi di richieste quando TeamDataResolver,
      // HistoricalTeamService e ContextResearcher lavorano
      // consecutivamente sulla stessa partita.
      // ========================================================

      await ApiRateLimiter.wait();

      final response = await _client.get(uri);

      print(
        'SMARTBET HISTORICAL STATUS: '
        '${response.statusCode}',
      );

      if (response.statusCode != 200) {
        _negativeCache[cacheKey] = DateTime.now().toUtc();
        return null;
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        _negativeCache[cacheKey] = DateTime.now().toUtc();
        return null;
      }

      final errors = decoded['errors'];

      if (errors is Map && errors.isNotEmpty) {
        print('HISTORICAL API ERROR:');
        print(errors);

        _negativeCache[cacheKey] = DateTime.now().toUtc();
        return null;
      }

      final fixtures = decoded['response'];

      if (fixtures is! List || fixtures.isEmpty) {
        print(
          'SMARTBET HISTORICAL: '
          'nessuna fixture trovata',
        );

        _negativeCache[cacheKey] = DateTime.now().toUtc();
        return null;
      }

      print(
        'FIXTURE TOTALI API: '
        '${fixtures.length}',
      );

      try {
        await B92FixtureEvidenceCache.instance.observe(fixtures,
          observedAt: DateTime.now().toUtc());
      } catch (_) {
        // Research archive cannot block the stable historical calculation.
      }

      final data = _calculateStatistics(
        fixtures,
        teamId: teamId,
        teamName: teamName,
        season: season,
        leagueId: leagueId,
        leagueName: leagueName,
        referenceDate: referenceDate,
      );

      if (data == null) {
        _negativeCache[cacheKey] = DateTime.now().toUtc();
      } else {
        _negativeCache.remove(cacheKey);
        _cache[cacheKey] = data;
      }

      return data;
    } catch (e) {
      print('SMARTBET HISTORICAL EXCEPTION: $e');

      _negativeCache[cacheKey] = DateTime.now().toUtc();

      return null;
    }
  }

  // ============================================================
  // CALCOLO STATISTICHE
  // ============================================================

  HistoricalTeamData? _calculateStatistics(
    List<dynamic> fixtures, {
    required int teamId,
    required String teamName,
    required int season,
    required int leagueId,
    required String leagueName,
    required DateTime referenceDate,
  }) {
    int matchesPlayed = 0;

    int wins = 0;
    int draws = 0;
    int losses = 0;

    int goalsFor = 0;
    int goalsAgainst = 0;

    int homeMatches = 0;
    int homeWins = 0;
    int homeDraws = 0;
    int homeLosses = 0;

    int awayMatches = 0;
    int awayWins = 0;
    int awayDraws = 0;
    int awayLosses = 0;

    int ignoredNotFinished = 0;
    int ignoredInvalidGoals = 0;
    int ignoredInvalidTeam = 0;
    int ignoredInvalidDate = 0;
    int ignoredAfterReferenceDate = 0;

    final historicalFixtures = <HistoricalFixtureSample>[];

    for (final item in fixtures) {
      if (item is! Map<String, dynamic>) {
        continue;
      }

      final fixture = item['fixture'];
      final teams = item['teams'];
      final goals = item['goals'];
      final league = item['league'];

      if (fixture is! Map<String, dynamic> ||
          teams is! Map<String, dynamic> ||
          goals is! Map<String, dynamic>) {
        continue;
      }

      // ========================================================
      // CONTROLLO DATA PRE-MATCH
      // ========================================================
      //
      // Per backtest e analisi storiche possono essere utilizzate
      // esclusivamente partite disputate PRIMA della gara target.
      //
      // In questo modo nessun risultato futuro può contaminare
      // le statistiche disponibili al momento del pronostico.
      // ========================================================

      final fixtureDate = DateTime.tryParse(fixture['date']?.toString() ?? '');

      if (fixtureDate == null) {
        ignoredInvalidDate++;
        continue;
      }

      if (!fixtureDate.isBefore(referenceDate)) {
        ignoredAfterReferenceDate++;
        continue;
      }

      // ========================================================
      // CONTROLLO STATO PARTITA
      // ========================================================

      final statusData = fixture['status'];

      String statusShort = '';

      if (statusData is Map<String, dynamic>) {
        statusShort =
            statusData['short']?.toString().toUpperCase().trim() ?? '';
      }

      // --------------------------------------------------------
      // IMPORTANTISSIMO:
      //
      // Una fixture futura/non terminata NON deve entrare
      // nelle statistiche.
      // --------------------------------------------------------

      if (!_finishedStatuses.contains(statusShort)) {
        ignoredNotFinished++;
        continue;
      }

      // ========================================================
      // CONTROLLO SQUADRE
      // ========================================================

      final home = teams['home'];
      final away = teams['away'];

      if (home is! Map<String, dynamic> || away is! Map<String, dynamic>) {
        ignoredInvalidTeam++;
        continue;
      }

      final homeId = _toInt(home['id']);
      final awayId = _toInt(away['id']);

      if (homeId != teamId && awayId != teamId) {
        ignoredInvalidTeam++;
        continue;
      }

      // ========================================================
      // CONTROLLO RISULTATO
      // ========================================================

      final homeGoals = _nullableInt(goals['home']);

      final awayGoals = _nullableInt(goals['away']);

      // --------------------------------------------------------
      // NULL NON DEVE DIVENTARE ZERO.
      // --------------------------------------------------------

      if (homeGoals == null || awayGoals == null) {
        ignoredInvalidGoals++;
        continue;
      }

      // ========================================================
      // PARTITA VALIDA
      // ========================================================

      final isHome = homeId == teamId;

      final opponent = isHome ? away : home;

      final opponentId = _toInt(opponent['id']);

      final opponentName = opponent['name']?.toString().trim() ?? '';

      final teamGoals = isHome ? homeGoals : awayGoals;

      final opponentGoals = isHome ? awayGoals : homeGoals;

      final result = teamGoals > opponentGoals
          ? 'V'
          : teamGoals == opponentGoals
          ? 'X'
          : 'S';

      final fixtureId = _toInt(fixture['id']);

      final round = league is Map<String, dynamic>
          ? league['round']?.toString().trim() ?? ''
          : '';

      historicalFixtures.add(
        HistoricalFixtureSample(
          fixtureId: fixtureId,
          date: fixtureDate,
          opponentId: opponentId,
          opponentName: opponentName.isEmpty
              ? 'Avversario sconosciuto'
              : opponentName,
          isHome: isHome,
          goalsFor: teamGoals,
          goalsAgainst: opponentGoals,
          result: result,
          round: round,
        ),
      );

      matchesPlayed++;

      // ========================================================
      // CASA
      // ========================================================

      if (homeId == teamId) {
        homeMatches++;

        goalsFor += homeGoals;
        goalsAgainst += awayGoals;

        if (homeGoals > awayGoals) {
          wins++;
          homeWins++;
        } else if (homeGoals == awayGoals) {
          draws++;
          homeDraws++;
        } else {
          losses++;
          homeLosses++;
        }
      }
      // ========================================================
      // TRASFERTA
      // ========================================================
      else if (awayId == teamId) {
        awayMatches++;

        goalsFor += awayGoals;
        goalsAgainst += homeGoals;

        if (awayGoals > homeGoals) {
          wins++;
          awayWins++;
        } else if (awayGoals == homeGoals) {
          draws++;
          awayDraws++;
        } else {
          losses++;
          awayLosses++;
        }
      }
    }

    historicalFixtures.sort((a, b) => a.date.compareTo(b.date));

    // ==========================================================
    // LOG FILTRAGGIO
    // ==========================================================

    print('');
    print('SMARTBET HISTORICAL FILTER');

    print('Fixture API: ${fixtures.length}');

    print(
      'Partite concluse utilizzate: '
      '$matchesPlayed',
    );

    print(
      'Ignorate non concluse: '
      '$ignoredNotFinished',
    );

    print(
      'Ignorate successive alla data riferimento: '
      '$ignoredAfterReferenceDate',
    );

    print(
      'Ignorate con data non valida: '
      '$ignoredInvalidDate',
    );

    print(
      'Ignorate senza risultato: '
      '$ignoredInvalidGoals',
    );

    print(
      'Ignorate squadra non valida: '
      '$ignoredInvalidTeam',
    );

    // ==========================================================
    // NESSUNA PARTITA GIOCATA
    // ==========================================================

    if (matchesPlayed == 0) {
      print('');
      print('========================================');
      print('NESSUNA PARTITA CONCLUSA');
      print('========================================');
      print('Squadra: $teamName');
      print('Stagione: $season');

      print(
        'Le fixture esistono ma non risultano '
        'ancora partite concluse utilizzabili.',
      );

      print('========================================');

      return null;
    }

    // ==========================================================
    // RISULTATO
    // ==========================================================

    print('');
    print('========================================');
    print('SMARTBET HISTORICAL RISULTATO');
    print('========================================');
    print('Squadra: $teamName');
    print('Partite: $matchesPlayed');
    print('Vittorie: $wins');
    print('Pareggi: $draws');
    print('Sconfitte: $losses');
    print('Gol fatti: $goalsFor');
    print('Gol subiti: $goalsAgainst');

    print(
      'Casa: '
      '$homeWins V / '
      '$homeDraws X / '
      '$homeLosses S',
    );

    print(
      'Trasferta: '
      '$awayWins V / '
      '$awayDraws X / '
      '$awayLosses S',
    );

    print('========================================');

    return HistoricalTeamData(
      originalTeamId: teamId,
      originalTeamName: teamName,
      season: season,
      leagueId: leagueId,
      leagueName: leagueName,
      matchesPlayed: matchesPlayed,
      wins: wins,
      draws: draws,
      losses: losses,
      goalsFor: goalsFor,
      goalsAgainst: goalsAgainst,
      homeMatches: homeMatches,
      homeWins: homeWins,
      homeDraws: homeDraws,
      homeLosses: homeLosses,
      awayMatches: awayMatches,
      awayWins: awayWins,
      awayDraws: awayDraws,
      awayLosses: awayLosses,
      fixtures: historicalFixtures,
    );
  }

  // ============================================================
  // HEADERS
  // ============================================================

  // ============================================================
  // CONVERSIONE INT
  // ============================================================

  int _toInt(dynamic value) {
    if (value is int) {
      return value;
    }

    if (value is double) {
      return value.round();
    }

    if (value is String) {
      return int.tryParse(value) ?? 0;
    }

    return 0;
  }

  // ============================================================
  // CONVERSIONE INT NULLABLE
  // ============================================================

  int? _nullableInt(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    if (value is double) {
      return value.round();
    }

    if (value is String) {
      return int.tryParse(value);
    }

    return null;
  }

  // ============================================================
  // CACHE
  // ============================================================

  static void clearCache() {
    _cache.clear();
    _negativeCache.clear();
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  void dispose() {
    _client.close();
  }
}
