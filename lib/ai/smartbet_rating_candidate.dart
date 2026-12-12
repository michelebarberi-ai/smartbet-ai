import 'dart:math' as math;

/// A verified regulation-time result. The adapter must supply real
/// availability timestamps; kickoff alone is not evidence of availability.
class SmartBetRatingResult {
  final int fixtureId, homeId, awayId, homeGoals, awayGoals;
  final String competition, source;
  final DateTime kickoff, knownAt;
  final bool neutral;
  const SmartBetRatingResult({required this.fixtureId, required this.homeId,
    required this.awayId, required this.homeGoals, required this.awayGoals,
    required this.competition, required this.source, required this.kickoff,
    required this.knownAt, required this.neutral});

  bool get valid => fixtureId > 0 && homeId > 0 && awayId > 0 &&
    homeId != awayId && homeGoals >= 0 && awayGoals >= 0 &&
    competition.trim().isNotEmpty && source.trim().isNotEmpty &&
    knownAt.isAfter(kickoff);

  bool sameAs(SmartBetRatingResult other) =>
    fixtureId == other.fixtureId && homeId == other.homeId &&
    awayId == other.awayId && homeGoals == other.homeGoals &&
    awayGoals == other.awayGoals && competition == other.competition &&
    kickoff == other.kickoff && knownAt == other.knownAt &&
    neutral == other.neutral && source == other.source;
}

class SmartBetRatingForecast {
  final int homeSamples, awaySamples, referenceSamples;
  final double homeRating, awayRating, homeExpectedGoals, awayExpectedGoals;
  final double homeWin, draw, awayWin, over15, over25, bothScore;
  const SmartBetRatingForecast({required this.homeSamples,
    required this.awaySamples, required this.referenceSamples,
    required this.homeRating, required this.awayRating,
    required this.homeExpectedGoals, required this.awayExpectedGoals,
    required this.homeWin, required this.draw, required this.awayWin,
    required this.over15, required this.over25, required this.bothScore});
}

/// B92 experimental statistical brain. No odds or other engine outputs.
/// Fixed research parameters are not learned/calibrated yet.
class SmartBetRatingCandidate {
  const SmartBetRatingCandidate();
  static const modelVersion = 'B92_ELO_POISSON_V1';
  static const parameterVersion = 'research_v1';
  static const minimumTeamMatches = 5;
  static const minimumCompetitionMatches = 20;
  static const initialRating = 1500.0;
  static const k = 24.0;
  static const homeAdvantage = 55.0;

  SmartBetRatingForecast? predict({
    required Iterable<SmartBetRatingResult> history,
    required int fixtureId, required int homeId, required int awayId,
    required String competition, required DateTime kickoff,
    required DateTime asOf, required bool neutral,
  }) {
    if (fixtureId <= 0 || homeId <= 0 || awayId <= 0 ||
        homeId == awayId || competition.trim().isEmpty ||
        !asOf.isBefore(kickoff)) return null;

    final unique = <int, SmartBetRatingResult>{};
    final conflicts = <int>{};
    for (final r in history) {
      if (!r.valid || r.fixtureId == fixtureId ||
          !r.knownAt.isBefore(asOf)) continue;
      final old = unique[r.fixtureId];
      if (old != null && !old.sameAs(r)) conflicts.add(r.fixtureId);
      unique.putIfAbsent(r.fixtureId, () => r);
    }
    for (final id in conflicts) {
      unique.remove(id);
    }
    final rows = unique.values.where((r) =>
      r.competition == competition).toList();
    if (rows.length < minimumCompetitionMatches) return null;
    final ratings = <int, double>{};
    final counts = <int, int>{};
    final graph = <int, Set<int>>{};
    final expected = <int, double>{};
    final events = <_RatingEvent>[
      for (final row in rows) ...[
        _RatingEvent(row, false), _RatingEvent(row, true),
      ],
    ]..sort((a, b) {
      final time = a.time.compareTo(b.time);
      if (time != 0) return time;
      // At equal timestamps, do not use newly arriving results for kickoff.
      if (a.resolved != b.resolved) return a.resolved ? 1 : -1;
      return a.row.fixtureId.compareTo(b.row.fixtureId);
    });
    double rating(int id) => ratings[id] ?? initialRating;
    double homeGoals = 0, awayGoals = 0;
    var venueMatches = 0;
    double allGoals = 0;
    for (final e in events) {
      final r = e.row;
      if (!e.resolved) {
        final gap = rating(r.homeId) - rating(r.awayId) +
          (r.neutral ? 0 : homeAdvantage);
        expected[r.fixtureId] = 1 / (1 + math.pow(10, -gap / 400));
        continue;
      }
      final actual = r.homeGoals == r.awayGoals ? .5 :
        (r.homeGoals > r.awayGoals ? 1.0 : 0.0);
      final delta = k * (actual - expected[r.fixtureId]!);
      ratings[r.homeId] = rating(r.homeId) + delta;
      ratings[r.awayId] = rating(r.awayId) - delta;
      counts.update(r.homeId, (n) => n + 1, ifAbsent: () => 1);
      counts.update(r.awayId, (n) => n + 1, ifAbsent: () => 1);
      (graph[r.homeId] ??= <int>{}).add(r.awayId);
      (graph[r.awayId] ??= <int>{}).add(r.homeId);
      allGoals += r.homeGoals + r.awayGoals;
      if (!r.neutral) {
        homeGoals += r.homeGoals;
        awayGoals += r.awayGoals;
        venueMatches++;
      }
    }
    final h = counts[homeId] ?? 0, a = counts[awayId] ?? 0;
    if (h < minimumTeamMatches || a < minimumTeamMatches ||
        !_connected(graph, homeId, awayId)) return null;
    // Shrink rates towards explicit research priors (not measured facts).
    final mean = (allGoals + 20 * 2.6) / (2 * (rows.length + 20));
    final homeBase = neutral ? mean : (homeGoals + 20 * 1.45) /
        (venueMatches + 20);
    final awayBase = neutral ? mean : (awayGoals + 20 * 1.15) /
        (venueMatches + 20);
    final gap = rating(homeId) - rating(awayId);
    final factor = math.exp((gap / 800).clamp(-1.5, 1.5).toDouble());
    final lambdaH = (homeBase * factor).clamp(.05, 8.0).toDouble();
    final lambdaA = (awayBase / factor).clamp(.05, 8.0).toDouble();
    final ph = _poisson(lambdaH), pa = _poisson(lambdaA);
    double win = 0, draw = 0, loss = 0, over15 = 0, over25 = 0, btts = 0;
    for (var i = 0; i < ph.length; i++) {
      for (var j = 0; j < pa.length; j++) {
        final p = ph[i] * pa[j];
        if (i > j) { win += p; } else if (i == j) { draw += p; }
        else { loss += p; }
        if (i + j >= 2) over15 += p;
        if (i + j >= 3) over25 += p;
        if (i > 0 && j > 0) btts += p;
      }
    }
    final mass = win + draw + loss;
    return SmartBetRatingForecast(homeSamples: h, awaySamples: a,
      referenceSamples: rows.length, homeRating: rating(homeId),
      awayRating: rating(awayId), homeExpectedGoals: lambdaH,
      awayExpectedGoals: lambdaA, homeWin: win / mass, draw: draw / mass,
      awayWin: loss / mass, over15: over15 / mass, over25: over25 / mass,
      bothScore: btts / mass);
  }

  static bool _connected(Map<int, Set<int>> graph, int from, int to) {
    final visited = <int>{from}, queue = <int>[from];
    for (var i = 0; i < queue.length; i++) {
      if (queue[i] == to) return true;
      for (final id in graph[queue[i]] ?? const <int>{}) {
        if (visited.add(id)) queue.add(id);
      }
    }
    return false;
  }

  static List<double> _poisson(double lambda) {
    // At lambda <= 8 the omitted mass above 60 is negligible.
    final values = <double>[math.exp(-lambda)];
    for (var i = 1; i <= 60; i++) {
      values.add(values.last * lambda / i);
    }
    final mass = values.fold<double>(0, (a, b) => a + b);
    return values.map((p) => p / mass).toList(growable: false);
  }
}

class _RatingEvent {
  final SmartBetRatingResult row;
  final bool resolved;
  const _RatingEvent(this.row, this.resolved);
  DateTime get time => resolved ? row.knownAt : row.kickoff;
}
