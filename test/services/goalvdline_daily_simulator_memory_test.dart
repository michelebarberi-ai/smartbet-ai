import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../lib/ai/goalvdline_autonomous_simulator.dart';
import '../../lib/models/match_model.dart';
import '../../lib/services/goalvdline_daily_simulator_memory.dart';
import '../../lib/services/goalvdline_b92_fixture_evidence.dart';
import '../../lib/services/goalvdline_daily_simulator_history.dart';
import '../../lib/services/goalvdline_daily_simulator_run.dart';

final cutoff=DateTime.utc(2026,12,16,10);
final kickoff=cutoff.add(const Duration(hours:4));
MatchModel fixture(int id,{int away=2})=>MatchModel.fromApi({
  'fixture':{'id':id,'date':kickoff.toIso8601String(),'status':{'short':'NS'}},
  'league':{'id':1,'name':'Serie A','country':'Italy','season':2026},
  'teams':{'home':{'id':1,'name':'Home'},'away':{'id':away,'name':'Away'}},
});

List<SimulatorMatchEvidence> evidence()=>[
  for(var i=100;i<120;i++) SimulatorMatchEvidence(fixtureId:i,homeId:1,awayId:2,
    homeShotsOnTarget:6,awayShotsOnTarget:4,homeGoals:2,awayGoals:1,
    competition:'1',source:'synthetic test',
    kickoff:cutoff.subtract(const Duration(days:3)),
    knownAt:cutoff.subtract(const Duration(days:1))),
];

AutonomousSimulationReport simulate({int seed=0})=>
  const GoalVdLineAutonomousSimulator().simulate(
    history:evidence(),fixtureId:1,homeId:1,awayId:2,competition:'1',
    kickoff:kickoff,asOf:cutoff,neutral:false,simulations:20000,seed:seed)!;

Map<String,dynamic> result(int id,{int h=2,int a=1,int away=2,
    String status='FT',bool withHalf=true,int hh=0,int ha=0,
    DateTime? time})=> {
  'fixture':{'id':id,'date':(time??kickoff).toIso8601String(),'status':{'short':status}},
  'league':{'id':1,'season':2026},
  'teams':{'home':{'id':1},'away':{'id':away}},
  'goals':{'home':h,'away':a},
  'score':{'fulltime':{'home':h,'away':a},
    if(withHalf) 'halftime':{'home':hh,'away':ha}},
};

Future<DailySimulatorCaptureStatus> capture(DailySimulatorMemory memory,int id,
    AutonomousSimulationReport report)=>memory.capture(match:fixture(id),asOf:cutoff,
      completedAt:cutoff,simulation:report);

void main() {
  test('first actual pre-match snapshot survives reload and cannot be overwritten', () async {
    SharedPreferences.setMockInitialValues({});
    var clock=cutoff;
    final archive=DailySimulatorMemory(persistent:true,clock:()=>clock);
    final first=simulate(),different=simulate(seed:99);
    expect(await capture(archive,1,first),DailySimulatorCaptureStatus.recorded);
    expect(await capture(archive,1,different),DailySimulatorCaptureStatus.alreadyRecorded);
    final reopened=DailySimulatorMemory(persistent:true,clock:()=>clock);
    final row=(await reopened.records()).single;
    expect(row.forecast.exactScores,first.exactScores);
    expect(row.forecast.halftimeScores,first.halftimeScores);
    expect(row.forecast.probabilities,first.probabilities);
    expect(row.forecast.recordedAt,cutoff);
    expect((await reopened.summary()).pending,1);
    clock=kickoff;
    expect(await capture(reopened,2,first),DailySimulatorCaptureStatus.expired);
    expect((await reopened.records()).length,1);
  });

  test('verified FT and HT reconcile with original simulation; no invented halftime', () async {
    var clock=cutoff;
    final archive=DailySimulatorMemory(clock:()=>clock);
    final sim=simulate();
    await capture(archive,1,sim);
    clock=kickoff.add(const Duration(hours:1));
    expect(await archive.observeRows([result(1)],observedAt:clock),0);
    clock=kickoff.add(const Duration(hours:3));
    final modal=sim.exactScores.keys.first.split('-').map(int.parse).toList();
    expect(await archive.observeRows([
      result(987),result(1,status:'2H'),
      result(1,h:modal[0],a:modal[1],withHalf:false),
    ],observedAt:clock),1);
    clock=clock.add(const Duration(seconds:1));
    var summary=await archive.summary();
    expect(summary.recorded,1);
    expect(summary.resolved,1);
    expect(summary.exactHits,1);
    expect(summary.pending,0);
    expect(summary.halftimeResolved,0);
    final record=(await archive.records()).single;
    expect(record.actual!.halftimeScore,isNull);
    final key=record.actual!.result;
    final brier=['1','X','2'].fold<double>(0,(n,k) {
      final delta=sim.probabilities[k]!-(key==k?1:0);
      return n+delta*delta;
    });
    expect(summary.brier,closeTo(brier,1e-12));
    final goalDelta=(modal[0]>0 && modal[1]>0?1.0:0.0)-sim.probabilities['GOAL']!;
    expect(summary.marketBrier['GOAL'],closeTo(goalDelta*goalDelta,1e-12));
    expect(summary.marketResidual['GOAL'],closeTo(goalDelta,1e-12));
    expect(summary.marketBrier.length,12);
    expect(await archive.observeRows([
      result(1,h:modal[0],a:modal[1],hh:0,ha:0),
    ],observedAt:clock),0);
    clock=clock.add(const Duration(seconds:1));
    summary=await archive.summary();
    expect(summary.halftimeResolved,1);
    expect((await archive.records()).single.actual!.halftimeScore,'0-0');
    // HT was not known at the earlier cutoff.
    expect((await archive.summary(asOf:clock.subtract(const Duration(seconds:1))))
      .halftimeResolved,0);
  });

  test('identity and conflicting final or half-time scores quarantine records', () async {
    var clock=cutoff;
    final archive=DailySimulatorMemory(clock:()=>clock);
    final sim=simulate();
    for(var i=1;i<=3;i++) {await capture(archive,i,sim);}
    clock=kickoff.add(const Duration(hours:3));
    await archive.observeRows([
      result(1,away:99), result(2), result(2,h:3),
      result(3,hh:0), result(3,hh:1),
    ],observedAt:clock);
    clock=clock.add(const Duration(seconds:1));
    final summary=await archive.summary();
    expect(summary.recorded,3);
    expect(summary.excluded,3);
    expect(summary.resolved,0);
    expect(summary.pending,0);
    expect(summary.brier,isNull);
  });

  test('foreground reconciliation caps batch, skips early and throttles retries', () async {
    var clock=cutoff;
    final archive=DailySimulatorMemory(clock:()=>clock);
    final sim=simulate();
    for(var i=1;i<=22;i++) {await capture(archive,i,sim);}
    final batches=<List<int>>[];
    Future<List<dynamic>> fetch(List<int> ids) async {
      batches.add(ids.toList());
      return [result(9999)];
    }
    await archive.resolvePending(fetch);
    expect(batches,isEmpty);
    clock=kickoff.add(const Duration(hours:3));
    await archive.resolvePending(fetch);
    await archive.resolvePending(fetch);
    await archive.resolvePending(fetch);
    expect(batches.map((b)=>b.length),[20,2]);
    expect(batches.expand((b)=>b).toSet().length,22);
    clock=clock.add(const Duration(hours:6));
    await archive.resolvePending(fetch);
    expect(batches.last.length,20);
    expect((await archive.summary()).pending,22);
  });

  test('run service stores completed forecasts but discards a cancelled worker', () async {
    final archive=DailySimulatorMemory(clock:()=>cutoff);
    final cache=B92FixtureEvidenceCache();
    cache.ingest([
      for(var i=100;i<120;i++) {
        ...result(i,time:cutoff.subtract(const Duration(days:3))),
        'statistics':[
          {'team':{'id':1},'statistics':[{'type':'Shots on Goal','value':6}]},
          {'team':{'id':2},'statistics':[{'type':'Shots on Goal','value':4}]},
        ],
      },
    ],observedAt:cutoff.subtract(const Duration(days:1)));
    final history=DailySimulatorHistory(cache:cache,clock:()=>cutoff,
      coolingDown:()=>false,loadSeason:(_,__) async=>[],loadDetails:(_) async=>[]);
    var cancelled=false;
    var cancelWorker=false;
    final service=DailySimulatorRunService(history:history,clock:()=>cutoff,memory:archive,
      worker:(input) async {
        if(cancelWorker) cancelled=true;
        return simulateDailyFixture(input);
      });
    final first=await service.run([fixture(1)],enrich:false);
    expect(first.reports.single.memoryStatus,DailySimulatorCaptureStatus.recorded);
    final repeat=await service.run([fixture(1)],enrich:false);
    expect(repeat.reports.single.memoryStatus,DailySimulatorCaptureStatus.alreadyRecorded);
    cancelWorker=true;
    final interrupted=await service.run([fixture(2)],enrich:false,cancelled:()=>cancelled);
    expect(interrupted.reports,isEmpty);
    expect((await archive.records()).map((r)=>r.forecast.fixtureId),[1]);
  });
}
