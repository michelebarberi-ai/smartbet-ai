import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'api_rate_limiter.dart';
import 'goalvdline_b92_fixture_evidence.dart';

class TeamFormData {
  final int teamId;
  final String teamName;

  final int matchesPlayed;
  final int wins;
  final int draws;
  final int losses;

  final int goalsFor;
  final int goalsAgainst;

  final int homeWins;
  final int homeDraws;
  final int homeLosses;

  final int awayWins;
  final int awayDraws;
  final int awayLosses;

  final List<String> recentResults;

  const TeamFormData({
    required this.teamId,
    required this.teamName,
    required this.matchesPlayed,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.homeWins,
    required this.homeDraws,
    required this.homeLosses,
    required this.awayWins,
    required this.awayDraws,
    required this.awayLosses,
    required this.recentResults,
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

  double get goalDifference {
    return (goalsFor - goalsAgainst).toDouble();
  }

  double get formPoints {
    if (matchesPlayed == 0) {
      return 0;
    }

    return ((wins * 3) + draws) / (matchesPlayed * 3);
  }

  int get formScore {
    return (formPoints * 100).round().clamp(0, 100);
  }

  int get attackScore {
    if (matchesPlayed == 0) {
      return 0;
    }

    final score = (goalsPerMatch / 3) * 100;

    return score.round().clamp(0, 100);
  }

  int get defenseScore {
    if (matchesPlayed == 0) {
      return 0;
    }

    final score = 100 - ((concededPerMatch / 3) * 100);

    return score.round().clamp(0, 100);
  }

  int get homePerformance {
    final total = homeWins + homeDraws + homeLosses;

    if (total == 0) {
      return 50;
    }

    final points = (homeWins * 3) + homeDraws;

    return ((points / (total * 3)) * 100).round().clamp(0, 100);
  }

  int get awayPerformance {
    final total = awayWins + awayDraws + awayLosses;

    if (total == 0) {
      return 50;
    }

    final points = (awayWins * 3) + awayDraws;

    return ((points / (total * 3)) * 100).round().clamp(0, 100);
  }
}

class TeamFormService {
  final http.Client _client;

  TeamFormService({http.Client? client}) : _client = client ?? http.Client();

  // ============================================================
  // CACHE
  // ============================================================

  static final _cache = <String, _FormWindow>{};
  static const _cacheDuration = Duration(minutes: 30);
  static final _inFlight = <String, Future<_FormWindow?>>{};

  /// Read an already observed form. The prospective trial must never fetch
  /// new data or borrow statistics that arrived after the prediction.
  static TeamFormData? cachedAt({
    required int teamId,
    required int fixtureId,
    required DateTime kickoff,
    required DateTime asOf,
    int last = 10,
  }) {
    final window = _cache['$teamId-$last'];
    if (window == null ||
        !asOf.isBefore(kickoff) ||
        window.observedAt.isAfter(asOf) ||
        asOf.difference(window.observedAt) >= _cacheDuration) {
      return null;
    }
    return window.form(teamId, fixtureId, kickoff);
  }

  /// Fetch once per team. Apply each caller's own fixture and time exclusions
  /// after awaiting a shared request, including on a cache hit.
  Future<TeamFormData?> getTeamForm({
    required int teamId,
    int last = 10,
    int? fixtureId,
    DateTime? before,
  }) async {
    if (teamId <= 0 || last <= 0) return null;
    final key = '$teamId-$last';
    final cached = _cache[key];
    final now = DateTime.now().toUtc();
    if (cached != null &&
        !cached.observedAt.isAfter(now) &&
        now.difference(cached.observedAt) < _cacheDuration) {
      return cached.form(teamId, fixtureId, before);
    }
    final operation = _inFlight[key] ??= _fetchTeamForm(
      teamId: teamId,
      last: last,
      cacheKey: key,
    );
    try {
      final window = await operation;
      return window?.form(teamId, fixtureId, before);
    } finally {
      if (identical(_inFlight[key], operation)) _inFlight.remove(key);
    }
  }

  Future<_FormWindow?> _fetchTeamForm({
    required int teamId,
    required int last,
    required String cacheKey,
  }) async {
    if (ApiRateLimiter.isCoolingDown) return null;
    final uri = Uri.parse('${ApiConfig.baseUrl}/fixtures').replace(
      queryParameters: {'team': teamId.toString(), 'last': last.toString()},
    );

    try {
      await ApiRateLimiter.wait();
      // Another in-flight team request may have reported provider throttling.
      if (ApiRateLimiter.isCoolingDown) return null;
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 18));
      ApiRateLimiter.noteProviderResponse(
        statusCode: response.statusCode,
        body: response.statusCode == 200 ? '' : response.body,
        retryAfter: response.headers['retry-after'],
      );

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);

      if (data['errors'] is Map && (data['errors'] as Map).isNotEmpty) {
        return null;
      }

      final responseData = data['response'];

      if (responseData is! List<dynamic>) {
        return null;
      }

      final observedAt = DateTime.now().toUtc();
      try {
        await B92FixtureEvidenceCache.instance.observe(
          responseData,
          observedAt: observedAt,
        );
      } catch (_) {
        // Research archive cannot block the stable form calculation.
      }
      final window = _FormWindow.read(responseData, observedAt, teamId, last);
      if (window.games.isEmpty) return null;
      _cache.removeWhere(
        (_, v) => observedAt.difference(v.observedAt) >= _cacheDuration,
      );
      _cache[cacheKey] = window;
      return window;
    } catch (_) {
      return null;
    }
  }

  static void clearCache() => _cache.clear();

  void dispose() => _client.close();
}

typedef _Game = ({
  int id,
  DateTime kickoff,
  int home,
  int away,
  int hg,
  int ag,
  String name,
});

class _FormWindow {
  final DateTime observedAt;
  final List<_Game> games;
  final int limit;
  const _FormWindow(this.observedAt, this.games, this.limit);

  static _Game? _parse(dynamic row, DateTime seen, int teamId) {
    if (row is! Map) return null;
    final fixture = row['fixture'], teams = row['teams'], score = row['score'];
    if (fixture is! Map || teams is! Map) return null;
    final home = teams['home'],
        away = teams['away'],
        status = fixture['status'];
    if (home is! Map || away is! Map || status is! Map) return null;
    final id = fixture['id'], h = home['id'], a = away['id'];
    final kickoff = DateTime.tryParse(fixture['date']?.toString() ?? '');
    if (id is! int ||
        id <= 0 ||
        h is! int ||
        a is! int ||
        h <= 0 ||
        a <= 0 ||
        h == a ||
        (teamId != h && teamId != a) ||
        kickoff == null ||
        !kickoff.isUtc ||
        !kickoff.isBefore(seen)) {
      return null;
    }
    final ft = score is Map ? score['fulltime'] : null;
    final code = status['short'];
    final goals = row['goals'];
    final dynamic result;
    if (code == 'FT') {
      if (goals is! Map ||
          (ft != null &&
              (ft is! Map ||
                  goals['home'] != ft['home'] ||
                  goals['away'] != ft['away']))) {
        return null;
      }
      result = goals;
    } else if ((code == 'AET' || code == 'PEN') && ft is Map) {
      // Winner after extra time or penalties is not the 90-minute result.
      result = ft;
    } else {
      return null;
    }
    final hg = result['home'], ag = result['away'];
    if (hg is! int || ag is! int || hg < 0 || ag < 0) return null;
    return (
      id: id,
      kickoff: kickoff,
      home: h,
      away: a,
      hg: hg,
      ag: ag,
      name: (h == teamId ? home : away)['name']?.toString() ?? '',
    );
  }

  factory _FormWindow.read(
    List<dynamic> raw,
    DateTime seen,
    int teamId,
    int limit,
  ) {
    final byId = <int, _Game>{};
    final conflicts = <int>{};
    for (final item in raw) {
      final game = _parse(item, seen, teamId);
      if (game == null) continue;
      final old = byId[game.id];
      if (old != null &&
          (old.kickoff != game.kickoff ||
              old.home != game.home ||
              old.away != game.away ||
              old.hg != game.hg ||
              old.ag != game.ag)) {
        conflicts.add(game.id);
      }
      byId.putIfAbsent(game.id, () => game);
    }
    byId.removeWhere((id, _) => conflicts.contains(id));
    final games = byId.values.toList()
      ..sort((a, b) {
        final c = b.kickoff.compareTo(a.kickoff);
        return c == 0 ? a.id.compareTo(b.id) : c;
      });
    return _FormWindow(seen, games, limit);
  }

  TeamFormData? form(int teamId, int? fixtureId, DateTime? before) {
    int wins = 0;
    int draws = 0;
    int losses = 0;

    int goalsFor = 0;
    int goalsAgainst = 0;

    int homeWins = 0;
    int homeDraws = 0;
    int homeLosses = 0;

    int awayWins = 0;
    int awayDraws = 0;
    int awayLosses = 0;

    String teamName = '';

    final recentResults = <String>[];

    for (final game in games) {
      if (game.id == fixtureId ||
          (before != null && !game.kickoff.isBefore(before))) {
        continue;
      }
      if (recentResults.length >= limit) break;
      final isHome = game.home == teamId;
      if (teamName.isEmpty) teamName = game.name;
      final scored = isHome ? game.hg : game.ag;
      final conceded = isHome ? game.ag : game.hg;

      goalsFor += scored;
      goalsAgainst += conceded;

      // --------------------------------------------------------
      // RISULTATO
      // --------------------------------------------------------

      String result;

      if (scored > conceded) {
        wins++;
        result = 'W';

        if (isHome) {
          homeWins++;
        } else {
          awayWins++;
        }
      } else if (scored == conceded) {
        draws++;
        result = 'D';

        if (isHome) {
          homeDraws++;
        } else {
          awayDraws++;
        }
      } else {
        losses++;
        result = 'L';

        if (isHome) {
          homeLosses++;
        } else {
          awayLosses++;
        }
      }

      recentResults.add(result);
    }

    final matchesPlayed = wins + draws + losses;

    if (matchesPlayed == 0) {
      return null;
    }

    return TeamFormData(
      teamId: teamId,
      teamName: teamName,
      matchesPlayed: matchesPlayed,
      wins: wins,
      draws: draws,
      losses: losses,
      goalsFor: goalsFor,
      goalsAgainst: goalsAgainst,
      homeWins: homeWins,
      homeDraws: homeDraws,
      homeLosses: homeLosses,
      awayWins: awayWins,
      awayDraws: awayDraws,
      awayLosses: awayLosses,
      recentResults: List.unmodifiable(recentResults),
    );
  }
}
