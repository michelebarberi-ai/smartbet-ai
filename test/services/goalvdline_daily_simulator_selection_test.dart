import 'package:flutter_test/flutter_test.dart';
import '../../lib/ai/goalvdline_autonomous_simulator.dart';
import '../../lib/models/match_model.dart';
import '../../lib/services/goalvdline_daily_simulator_selection.dart';

final cutoff = DateTime.utc(2026, 12, 14, 10);
MatchModel fixture(int id, int h, int a, {int league=1, String status='NS',
    DateTime? kickoff, String type='domestic'}) => MatchModel.fromApi({
  'fixture': {'id': id, 'date': (kickoff ?? cutoff.add(const Duration(hours: 5))).toIso8601String(),
    'status': {'short': status}},
  'league': {'id': league, 'name': 'League', 'country': 'Italy'},
  'teams': {'home': {'id':h,'name':'Home'}, 'away':{'id':a,'name':'Away'}},
}, leagueType: type);

SimulatorMatchEvidence evidence(int id, int h, int a, {int league=1,
    DateTime? knownAt, int shots=5}) => SimulatorMatchEvidence(
  fixtureId:id, homeId:h, awayId:a, homeShotsOnTarget:shots,
  awayShotsOnTarget:shots, homeGoals:1, awayGoals:1,
  competition:'$league', source:'synthetic test',
  kickoff:cutoff.subtract(const Duration(days:2)),
  knownAt:knownAt ?? cutoff.subtract(const Duration(days:1)));

void main() {
  test('selects five by balanced real evidence, not prices or input order', () {
    final rows = <SimulatorMatchEvidence>[];
    for (var team=1; team<=12; team++) {
      for (var i=0; i<team+4; i++) {
        rows.add(evidence(team*100+i,team,99));
      }
    }
    final fixtures = [for(var i=1;i<=6;i++) fixture(i,i*2-1,i*2)];
    fixtures.first.odd=999;
    final chosen=DailySimulatorSelection.select(fixtures:fixtures.reversed,
      historyFor:(_)=>rows,asOf:cutoff);
    expect(chosen.map((c)=>c.match.fixtureId),[6,5,4,3,2]);
    expect(chosen.first.balancedMatches,15);
    expect(chosen.first.history.length,rows.length);
  });
  test('does not fill missing slots; excludes started, future-known, friendly and conflicting fixtures', () {
    final rows = [
      for(var i=0;i<20;i++) evidence(100+i,1,2),
      for(var i=0;i<8;i++) evidence(200+i,3,4,knownAt:cutoff),
      for(var i=0;i<5;i++) evidence(300+i,5,6,league:2),
    ];
    final candidates=DailySimulatorSelection.select(fixtures:[
      fixture(1,1,2),fixture(2,1,2,status:'FT'),fixture(3,3,4),
      fixture(4,1,2,kickoff:cutoff),fixture(5,1,2,type:'friendly'),
      fixture(6,1,2),fixture(6,1,3),fixture(7,5,6,league:2),
      fixture(1,1,2),
    ],historyFor:(_)=>rows,asOf:cutoff);
    expect(candidates.map((c)=>c.match.fixtureId),[1]);
    expect(candidates.single.competitionMatches,20);
    final c=candidates.single;
    expect(const GoalVdLineAutonomousSimulator().simulate(history:c.history,
      fixtureId:c.match.fixtureId,homeId:c.match.homeTeamId,
      awayId:c.match.awayTeamId,competition:'1',kickoff:c.kickoff,
      asOf:cutoff,neutral:false,simulations:1000),isNotNull);
  });
  test('competitive cups and women are eligible; full evidence has priority', () {
    final rows=[for(var i=0;i<20;i++) evidence(100+i,1,2)];
    final scoreRows=[for(var i=0;i<30;i++) evidence(300+i,3,4)];
    final selected=DailySimulatorSelection.select(fixtures:[
      fixture(1,1,2,type:'europeanCup'),fixture(2,3,4,type:'women'),
      fixture(3,3,4,type:'friendly'),
    ],historyFor:(_)=>rows,scoreHistoryFor:(_)=>scoreRows,asOf:cutoff);
    expect(selected.map((c)=>c.match.fixtureId),[1,2]);
    expect(selected.first.goalsOnly,isFalse);
    expect(selected.last.goalsOnly,isTrue);
    expect(selected.last.history.every((r)=>r.scoreOnly),isTrue);
  });
  test('duplicates and conflicting historical observations cannot inflate sample', () {
    final rows=[for(var i=0;i<20;i++) evidence(100+i,1,2)];
    rows.add(rows.first);
    rows.add(evidence(100,1,2,shots:6));
    expect(DailySimulatorSelection.select(fixtures:[fixture(1,1,2)],
      historyFor:(_)=>rows,asOf:cutoff),isEmpty);
  });
}
