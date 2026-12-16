import 'package:flutter_test/flutter_test.dart';
import '../../lib/ai/goalvdline_autonomous_simulator.dart';

final cutoff = DateTime.utc(2025, 3, 1);
SimulatorMatchEvidence row(int id, {int h = 1, int a = 2,
  int hs = 7, int awayShots = 2, int hg = 3, int ag = 0,
  String competition = 'league', DateTime? knownAt,
}) {
  final kickoff = DateTime.utc(2025, 1, 1).add(Duration(days: id));
  return SimulatorMatchEvidence(fixtureId: id, homeId: h, awayId: a,
    homeShotsOnTarget: hs, awayShotsOnTarget: awayShots,
    homeGoals: hg, awayGoals: ag, competition: competition, source: 'synthetic',
    kickoff: kickoff, knownAt: knownAt ?? kickoff.add(const Duration(hours: 3)));
}

List<SimulatorMatchEvidence> history() => List.generate(20, (i) => row(i + 1));
AutonomousSimulationReport? simulate(Iterable<SimulatorMatchEvidence> rows, {
  int home = 1, int away = 2, DateTime? asOf, int seed = 7,
}) => const GoalVdLineAutonomousSimulator().simulate(history: rows,
  fixtureId: 99, homeId: home, awayId: away, competition: 'league',
  kickoff: cutoff.add(const Duration(days: 1)), asOf: asOf ?? cutoff,
  neutral: true, simulations: 2000, seed: seed);

void main() {
  test('score-only direct goal model uses no invented shots or conversions', () {
    final raw=history().map((r)=>SimulatorMatchEvidence.scoreResult(
      fixtureId:r.fixtureId,homeId:r.homeId,awayId:r.awayId,homeGoals:r.homeGoals,
      awayGoals:r.awayGoals,competition:r.competition,source:r.source,
      kickoff:r.kickoff,knownAt:r.knownAt)).toList();
    expect(simulate(raw),isNull); // keep existing shot model isolated
    final report=const GoalVdLineAutonomousSimulator().simulate(history:raw,
      fixtureId:99,homeId:1,awayId:2,competition:'league',kickoff:cutoff.add(const Duration(days:1)),
      asOf:cutoff,neutral:true,goalsOnly:true,simulations:2000)!;
    expect(report.goalsOnly,isTrue);
    expect(report.meanHomeShotsOnTarget.isNaN,isTrue);
    expect(report.homeConversion.isNaN,isTrue);
    expect(report.homeProfile.matches,20);
    expect(report.meanHomeGoals,greaterThan(report.meanAwayGoals));
    expect(report.exactScores.values.fold<double>(0,(a,b)=>a+b),closeTo(1,1e-12));
    expect(report.probabilities['1']!+report.probabilities['X']!+report.probabilities['2']!,closeTo(1,1e-12));
  });
  test('own shot profiles generate reproducible coherent distributions', () {
    final r = simulate(history())!;
    final again = simulate(history().reversed)!;
    expect(r.probabilities, again.probabilities);
    expect(r.exactScores, again.exactScores);
    expect(r.halftimeScores, again.halftimeScores);
    expect(r.meanHomeShotsOnTarget, again.meanHomeShotsOnTarget);
    expect(r.homeProfile.matches, 20);
    expect(r.homeBaseShots, greaterThan(r.awayBaseShots));
    expect(r.meanHomeGoals, greaterThan(r.meanAwayGoals));
    final p = r.probabilities;
    expect(p['1']! + p['X']! + p['2']!, closeTo(1, 1e-12));
    expect(p['GOAL']! + p['NO GOAL']!, closeTo(1, 1e-12));
    expect(p['OVER 2.5']! + p['UNDER 2.5']!, closeTo(1, 1e-12));
    expect(p['OVER 1.5'], greaterThanOrEqualTo(p['OVER 2.5']!));
    expect(r.exactScores.values.fold<double>(0, (a, b) => a + b),
      closeTo(1, 1e-12));
    expect(r.meanPhaseGoals.fold<double>(0, (a, b) => a + b),
      closeTo(r.meanHomeGoals + r.meanAwayGoals, 1e-12));
  });

  test('half-time and phase distributions describe all trials, not the replay', () {
    final r = simulate(history())!;
    double sum(Iterable<double> values) => values.fold(0, (a,b) => a+b);
    expect(sum(r.halftimeScores.values), closeTo(1,1e-12));
    expect(sum(r.halftimeProbabilities.values), closeTo(1,1e-12));
    expect(r.halftimeScores.length, greaterThan(1));
    expect(r.meanHomeShotsOnTarget, greaterThanOrEqualTo(r.meanHomeGoals));
    expect(r.meanAwayShotsOnTarget, greaterThanOrEqualTo(r.meanAwayGoals));
    expect(r.phaseGoalProbabilities.length, 6);
    expect(sum(r.meanPhaseHomeGoals), closeTo(r.meanHomeGoals,1e-12));
    expect(sum(r.meanPhaseAwayGoals), closeTo(r.meanAwayGoals,1e-12));
    final fromScores = <String,double>{'1':0,'X':0,'2':0};
    for (final entry in r.halftimeScores.entries) {
      final score = entry.key.split('-').map(int.parse).toList();
      final result = score[0] > score[1] ? '1' : (score[0] == score[1] ? 'X' : '2');
      fromScores[result] = fromScores[result]! + entry.value;
    }
    for (final key in fromScores.keys) {
      expect(r.halftimeProbabilities[key], closeTo(fromScores[key]!,1e-12));
    }
    for (var i=0;i<6;i++) {
      expect(r.meanPhaseGoals[i],
        closeTo(r.meanPhaseHomeGoals[i]+r.meanPhaseAwayGoals[i],1e-12));
      expect(r.phaseGoalProbabilities[i], inInclusiveRange(0,1));
      expect(r.phaseGoalProbabilities[i], lessThanOrEqualTo(r.meanPhaseGoals[i]+1e-12));
    }
  });

  test('state and phase change intensity, and replay scores stay coherent', () {
    final r = simulate(history())!;
    expect(GoalVdLineAutonomousSimulator.intensityMultiplier(5, -1),
      greaterThan(GoalVdLineAutonomousSimulator.intensityMultiplier(5, 0)));
    expect(GoalVdLineAutonomousSimulator.intensityMultiplier(5, 1),
      lessThan(GoalVdLineAutonomousSimulator.intensityMultiplier(5, 0)));
    var h = 0, a = 0, htH = 0, htA = 0;
    double previous = 0;
    for (final g in r.illustrativeGoals) {
      expect(g.minute, inInclusiveRange(previous, 90));
      previous = g.minute;
      if (g.home) { h++; } else { a++; }
      expect(g.homeScore, h);
      expect(g.awayScore, a);
      if (g.minute < 45) {
        htH = h;
        htA = a;
      }
    }
    expect(r.illustrativeHalftime, '$htH-$htA');
    expect(r.illustrativeFulltime, '$h-$a');
  });

  test('unknown, late, duplicate or invalid evidence cannot inflate sample', () {
    final baseline = simulate(history())!;
    final extra = [...history(), row(1),
      row(21, knownAt: cutoff, hs: 50, hg: 40),
      row(99, hs: 50, hg: 40),
      row(22, competition: 'other'),
      row(23, hs: 1, hg: 2)];
    expect(simulate(extra)!.probabilities, baseline.probabilities);
    expect(simulate(extra)!.referenceMatches, 20);
    expect(simulate([...history(), row(1, hg: 2)]), isNull);
    expect(simulate(history().take(19)), isNull);
    expect(simulate(history(), home: 3), isNull);
    expect(simulate(history(), asOf: cutoff.add(const Duration(days: 1))), isNull);
  });
}
