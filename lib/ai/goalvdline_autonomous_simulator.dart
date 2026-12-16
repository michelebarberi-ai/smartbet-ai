import 'dart:math' as math;

/// Raw, verified regulation-time statistics. Adapters must attest source,
/// availability and fixture identity; never reconstruct historical availability.
class SimulatorMatchEvidence {
  final int fixtureId, homeId, awayId, homeShotsOnTarget, awayShotsOnTarget;
  final int homeGoals, awayGoals;
  final String competition, source;
  final DateTime kickoff, knownAt;
  /// Explicit score-only evidence: absent shots are not zero shots.
  final bool scoreOnly;
  const SimulatorMatchEvidence({
    required this.fixtureId, required this.homeId, required this.awayId,
    required this.homeShotsOnTarget, required this.awayShotsOnTarget,
    required this.homeGoals, required this.awayGoals,
    required this.competition, required this.source,
    required this.kickoff, required this.knownAt, this.scoreOnly = false,
  });

  factory SimulatorMatchEvidence.scoreResult({required int fixtureId,
    required int homeId, required int awayId, required int homeGoals,
    required int awayGoals, required String competition, required String source,
    required DateTime kickoff, required DateTime knownAt}) => SimulatorMatchEvidence(
      fixtureId: fixtureId, homeId: homeId, awayId: awayId, homeGoals: homeGoals,
      awayGoals: awayGoals, homeShotsOnTarget: -1, awayShotsOnTarget: -1,
      competition: competition, source: source, kickoff: kickoff, knownAt: knownAt,
      scoreOnly: true);

  // V1 excludes games where conversion cannot be reconstructed (e.g. some
  // own goals), rather than fabricating shots or conversion rates.
  bool get valid => fixtureId > 0 && homeId > 0 && awayId > 0 &&
    homeId != awayId && homeGoals >= 0 && awayGoals >= 0 &&
    (scoreOnly ? (homeShotsOnTarget == -1 && awayShotsOnTarget == -1) :
      (homeShotsOnTarget >= homeGoals && awayShotsOnTarget >= awayGoals &&
       homeShotsOnTarget <= 50 && awayShotsOnTarget <= 50)) &&
    competition.trim().isNotEmpty && source.trim().isNotEmpty &&
    knownAt.isAfter(kickoff);

  bool sameAs(SimulatorMatchEvidence r) =>
    scoreOnly == r.scoreOnly && fixtureId == r.fixtureId && homeId == r.homeId && awayId == r.awayId &&
    homeShotsOnTarget == r.homeShotsOnTarget &&
    awayShotsOnTarget == r.awayShotsOnTarget &&
    homeGoals == r.homeGoals && awayGoals == r.awayGoals &&
    competition == r.competition && source == r.source &&
    kickoff == r.kickoff && knownAt == r.knownAt;
}

class SimulatorTeamProfile {
  final int matches;
  final double shotsFor, shotsAgainst, conversionFor, conversionAgainst;
  const SimulatorTeamProfile(this.matches, this.shotsFor, this.shotsAgainst,
    this.conversionFor, this.conversionAgainst);
}

class SimulatorPhaseGoal {
  final double minute;
  final bool home;
  final int homeScore, awayScore;
  const SimulatorPhaseGoal(this.minute, this.home, this.homeScore, this.awayScore);
}

class AutonomousSimulationReport {
  final int simulations, referenceMatches;
  /// Reduced model never estimates shots or conversion from scores alone.
  final bool goalsOnly;
  final SimulatorTeamProfile homeProfile, awayProfile;
  final double homeBaseShots, awayBaseShots, homeConversion, awayConversion;
  final double meanHomeGoals, meanAwayGoals;
  /// Actual averages over simulated shot arrivals, not the baseline rates.
  final double meanHomeShotsOnTarget, meanAwayShotsOnTarget;
  final Map<String, double> probabilities, exactScores, halftimeScores;
  final Map<String, double> halftimeProbabilities;
  final List<double> meanPhaseGoals;
  final List<double> meanPhaseHomeGoals, meanPhaseAwayGoals;
  /// Fraction of trials with at least one goal in each 15-minute interval.
  final List<double> phaseGoalProbabilities;
  final List<SimulatorPhaseGoal> illustrativeGoals;
  final String illustrativeHalftime, illustrativeFulltime;
  const AutonomousSimulationReport({
    required this.simulations, required this.referenceMatches, this.goalsOnly = false,
    required this.homeProfile, required this.awayProfile,
    required this.homeBaseShots, required this.awayBaseShots,
    required this.homeConversion, required this.awayConversion,
    required this.meanHomeGoals, required this.meanAwayGoals,
    required this.meanHomeShotsOnTarget, required this.meanAwayShotsOnTarget,
    required this.probabilities, required this.exactScores,
    required this.halftimeScores, required this.halftimeProbabilities,
    required this.meanPhaseGoals, required this.meanPhaseHomeGoals,
    required this.meanPhaseAwayGoals, required this.phaseGoalProbabilities,
    required this.illustrativeGoals,
    required this.illustrativeHalftime, required this.illustrativeFulltime,
  });
}

/// Research-only third brain. No sibling model, xG or odds inputs.
/// Time-dependent marked point process: shot-on-target arrivals and goal
/// conversion, changing intensity as score and phase evolve.
class GoalVdLineAutonomousSimulator {
  const GoalVdLineAutonomousSimulator();
  static const modelVersion = 'B92_AUTONOMOUS_PHASE_V1';
  static const parameterVersion = 'research_v1';
  static const scoreModelVersion = 'B94_AUTONOMOUS_SCORE_V1';
  static const minimumTeamMatches = 5;
  static const minimumCompetitionMatches = 20;
  static const phaseFactors = [.92, .98, 1.02, .98, 1.04, 1.06];

  AutonomousSimulationReport? simulate({
    required Iterable<SimulatorMatchEvidence> history,
    required int fixtureId, required int homeId, required int awayId,
    required String competition, required DateTime kickoff,
    required DateTime asOf, required bool neutral,
    int simulations = 20000, int seed = 0, bool goalsOnly = false,
  }) {
    if (simulations < 1000 || simulations > 50000) {
      throw ArgumentError.value(simulations, 'simulations');
    }
    if (fixtureId <= 0 || homeId <= 0 || awayId <= 0 ||
        homeId == awayId || competition.trim().isEmpty ||
        !asOf.isBefore(kickoff)) return null;

    final unique = <int, SimulatorMatchEvidence>{};
    final conflicts = <int>{};
    for (final r in history) {
      if (!r.valid || (!goalsOnly && r.scoreOnly) || r.fixtureId == fixtureId ||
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
    final home = _TeamTotals(), away = _TeamTotals();
    var shots = 0, goals = 0, leagueHomeShots = 0, leagueAwayShots = 0;
    var leagueHomeGoals = 0, leagueAwayGoals = 0;
    for (final r in rows) {
      if (!r.scoreOnly) {
        shots += r.homeShotsOnTarget + r.awayShotsOnTarget;
        leagueHomeShots += r.homeShotsOnTarget;
        leagueAwayShots += r.awayShotsOnTarget;
      }
      goals += r.homeGoals + r.awayGoals;
      leagueHomeGoals += r.homeGoals;
      leagueAwayGoals += r.awayGoals;
      home.add(r, homeId);
      away.add(r, awayId);
    }
    if (home.matches < minimumTeamMatches || away.matches < minimumTeamMatches ||
        (goalsOnly ? goals == 0 : shots == 0)) return null;
    // The reduced model uses direct goal arrivals estimated only from actual
    // regulation-time goals. No shots, conversion, or xG is imputed.
    final double hs, awayShots, hc, ac;
    final SimulatorTeamProfile hp, ap;
    if (goalsOnly) {
      final leagueRate = goals / (2 * rows.length);
      double rate(int scored, int allowed, int n, int opponents, int venueGoals) {
        final attack = (scored + 5 * leagueRate) / (n + 5);
        final defense = (allowed + 5 * leagueRate) / (opponents + 5);
        final venue = neutral ? 1.0 : ((venueGoals + 20 * leagueRate) /
          (rows.length + 20) / leagueRate).clamp(.75, 1.25).toDouble();
        return (attack * defense / leagueRate * venue).clamp(.02, 8.0).toDouble();
      }
      hs = rate(home.goalsFor, away.goalsAgainst, home.matches, away.matches, leagueHomeGoals);
      awayShots = rate(away.goalsFor, home.goalsAgainst, away.matches, home.matches, leagueAwayGoals);
      hc = 1.0; ac = 1.0; // direct goal event, not a shot conversion estimate
      hp = SimulatorTeamProfile(home.matches, double.nan, double.nan, double.nan, double.nan);
      ap = SimulatorTeamProfile(away.matches, double.nan, double.nan, double.nan, double.nan);
    } else {
      final leagueShots = shots / (2 * rows.length);
      final leagueConversion = (goals + 5.0) / (shots + 20);
      hp = home.profile(leagueShots, leagueConversion);
      ap = away.profile(leagueShots, leagueConversion);
      final venueH = neutral ? 1.0 :
        ((leagueHomeShots + 20 * leagueShots) /
          (rows.length + 20) / leagueShots).clamp(.75, 1.25).toDouble();
      final venueA = neutral ? 1.0 :
        ((leagueAwayShots + 20 * leagueShots) /
          (rows.length + 20) / leagueShots).clamp(.75, 1.25).toDouble();
      hs = (hp.shotsFor * ap.shotsAgainst / leagueShots * venueH).clamp(.1, 18.0).toDouble();
      awayShots = (ap.shotsFor * hp.shotsAgainst / leagueShots * venueA).clamp(.1, 18.0).toDouble();
      hc = (hp.conversionFor * ap.conversionAgainst / leagueConversion).clamp(.02, .85).toDouble();
      ac = (ap.conversionFor * hp.conversionAgainst / leagueConversion).clamp(.02, .85).toDouble();
    }

    final rng = math.Random((fixtureId ^ seed ^ 0x524210) & 0x7fffffff);
    final counts = <String, int>{
      '1': 0, 'X': 0, '2': 0, '1X': 0, 'X2': 0, '12': 0,
      'GOAL': 0, 'NO GOAL': 0, 'OVER 1.5': 0, 'UNDER 1.5': 0,
      'OVER 2.5': 0, 'UNDER 2.5': 0,
    };
    final scoreCounts = <String, int>{};
    final halftimeCounts = <String, int>{};
    final htOutcomes = <String, int>{'1': 0, 'X': 0, '2': 0};
    final phaseGoals = List<int>.filled(6, 0);
    final phaseHomeGoals = List<int>.filled(6, 0);
    final phaseAwayGoals = List<int>.filled(6, 0);
    final phaseWithGoal = List<int>.filled(6, 0);
    final illustrative = <SimulatorPhaseGoal>[];
    var totalH = 0, totalA = 0, homeShots = 0, awayShotCount = 0;
    var half = '0-0', full = '0-0';
    for (var trial = 0; trial < simulations; trial++) {
      var h = 0, a = 0;
      for (var phase = 0; phase < 6; phase++) {
        final goalsAtStart = h + a;
        var time = phase * 15.0;
        final end = time + 15;
        while (true) {
          final hr = hs / 90 * intensityMultiplier(phase, h - a);
          final ar = awayShots / 90 * intensityMultiplier(phase, a - h);
          final rate = hr + ar;
          time += -math.log(1 - rng.nextDouble()) / rate;
          if (time >= end) break;
          final isHome = rng.nextDouble() < hr / rate;
          if (!goalsOnly) {
            if (isHome) { homeShots++; } else { awayShotCount++; }
            if (rng.nextDouble() >= (isHome ? hc : ac)) continue;
          }
          if (isHome) { h++; phaseHomeGoals[phase]++; }
          else { a++; phaseAwayGoals[phase]++; }
          phaseGoals[phase]++;
          if (trial == 0) {
            illustrative.add(SimulatorPhaseGoal(time, isHome, h, a));
          }
        }
        if (h + a > goalsAtStart) phaseWithGoal[phase]++;
        if (phase == 2) {
          final key = '$h-$a';
          halftimeCounts.update(key, (n) => n + 1, ifAbsent: () => 1);
          final result = h > a ? '1' : (h == a ? 'X' : '2');
          htOutcomes[result] = htOutcomes[result]! + 1;
          if (trial == 0) half = key;
        }
      }
      if (trial == 0) full = '$h-$a';
      totalH += h;
      totalA += a;
      void add(String market) => counts[market] = counts[market]! + 1;
      add(h > a ? '1' : (h == a ? 'X' : '2'));
      if (h >= a) add('1X');
      if (h <= a) add('X2');
      if (h != a) add('12');
      add(h > 0 && a > 0 ? 'GOAL' : 'NO GOAL');
      add(h + a >= 2 ? 'OVER 1.5' : 'UNDER 1.5');
      add(h + a >= 3 ? 'OVER 2.5' : 'UNDER 2.5');
      final key = '$h-$a';
      scoreCounts.update(key, (n) => n + 1, ifAbsent: () => 1);
    }
    Map<String, double> distribution(Map<String, int> counts) {
      final scores = counts.entries.toList()..sort((a, b) {
        final count = b.value.compareTo(a.value);
        return count != 0 ? count : a.key.compareTo(b.key);
      });
      return Map.unmodifiable({
        for (final e in scores) e.key: e.value / simulations,
      });
    }
    return AutonomousSimulationReport(
      simulations: simulations, referenceMatches: rows.length, goalsOnly: goalsOnly,
      homeProfile: hp, awayProfile: ap,
      homeBaseShots: goalsOnly ? double.nan : hs, awayBaseShots: goalsOnly ? double.nan : awayShots,
      homeConversion: goalsOnly ? double.nan : hc, awayConversion: goalsOnly ? double.nan : ac,
      meanHomeGoals: totalH / simulations, meanAwayGoals: totalA / simulations,
      meanHomeShotsOnTarget: goalsOnly ? double.nan : homeShots / simulations,
      meanAwayShotsOnTarget: goalsOnly ? double.nan : awayShotCount / simulations,
      probabilities: Map.unmodifiable({
        for (final e in counts.entries) e.key: e.value / simulations,
      }),
      exactScores: distribution(scoreCounts),
      halftimeScores: distribution(halftimeCounts),
      halftimeProbabilities: Map.unmodifiable({
        for (final e in htOutcomes.entries) e.key: e.value / simulations,
      }),
      meanPhaseGoals: List.unmodifiable(phaseGoals.map((n) => n / simulations)),
      meanPhaseHomeGoals: List.unmodifiable(phaseHomeGoals.map((n) => n / simulations)),
      meanPhaseAwayGoals: List.unmodifiable(phaseAwayGoals.map((n) => n / simulations)),
      phaseGoalProbabilities: List.unmodifiable(phaseWithGoal.map((n) => n / simulations)),
      illustrativeGoals: List.unmodifiable(illustrative),
      illustrativeHalftime: half, illustrativeFulltime: full,
    );
  }

  /// Uncalibrated scenario assumptions, not empirically learned effects.
  /// A trailing team increases its shot intensity, especially late.
  static double intensityMultiplier(int phase, int goalDifference) {
    final late = phase / 5;
    final state = goalDifference < 0 ? 1.08 + .14 * late :
      (goalDifference > 0 ? 1 - .06 - .08 * late : 1.0);
    return phaseFactors[phase] * state;
  }
}

class _TeamTotals {
  int matches = 0, shotsFor = 0, shotsAgainst = 0, goalsFor = 0, goalsAgainst = 0;
  void add(SimulatorMatchEvidence r, int team) {
    if (r.homeId != team && r.awayId != team) return;
    final home = r.homeId == team;
    matches++;
    if (!r.scoreOnly) {
      shotsFor += home ? r.homeShotsOnTarget : r.awayShotsOnTarget;
      shotsAgainst += home ? r.awayShotsOnTarget : r.homeShotsOnTarget;
    }
    goalsFor += home ? r.homeGoals : r.awayGoals;
    goalsAgainst += home ? r.awayGoals : r.homeGoals;
  }

  SimulatorTeamProfile profile(double shots, double conversion) =>
    SimulatorTeamProfile(matches,
      (shotsFor + 5 * shots) / (matches + 5),
      (shotsAgainst + 5 * shots) / (matches + 5),
      (goalsFor + 20 * conversion) / (shotsFor + 20),
      (goalsAgainst + 20 * conversion) / (shotsAgainst + 20));
}
