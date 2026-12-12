import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_b92_fixture_evidence.dart';
import 'package:smartbet_ai_new/services/goalvdline_b92_diego_context_adapter.dart';
import 'package:smartbet_ai_new/services/goalvdline_brain_memory.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/ai/diego_context_candidate.dart';

final kickoff = DateTime.utc(2025,1,1,12);
final known = kickoff.add(const Duration(hours:3));
Map<String,dynamic> row({int goals=2,bool shots=false}) => {
  'fixture':{'id':1,'date':kickoff.toIso8601String(),'status':{'short':'FT'}},
  'league':{'id':39},'teams':{'home':{'id':10},'away':{'id':20}},
  'goals':{'home':goals,'away':1},
  if(shots) 'statistics':[
    {'team':{'id':10},'statistics':[{'type':'Shots on Goal','value':5}]},
    {'team':{'id':20},'statistics':[{'type':'Shots on Goal','value':3}]},
  ],
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('persist and restore exact receipt times, including later shots and quarantine', () async {
    final a = B92FixtureEvidenceCache(persistent:true);
    final later=known.add(const Duration(days:1));
    await a.observe([row()],observedAt:known);
    await a.observe([row(shots:true)],observedAt:later);
    final b=B92FixtureEvidenceCache(persistent:true);
    await b.initialize();
    expect(b.ratings(39,later).single.knownAt,known);
    expect(b.shotHistory(39,later),isEmpty);
    expect(b.shotHistory(39,later.add(const Duration(seconds:1))).single.knownAt,later);
    await b.observe([row(goals:3)],observedAt:later);
    final c=B92FixtureEvidenceCache(persistent:true);
    await c.initialize();
    expect(c.ratings(39,later.add(const Duration(seconds:1))),isEmpty);
  });
  test('corrupt persisted data is never overwritten', () async {
    SharedPreferences.setMockInitialValues({B92FixtureEvidenceCache.storageKey:'{}'});
    final c=B92FixtureEvidenceCache(persistent:true);
    await expectLater(c.observe([row()],observedAt:known),throwsFormatException);
    expect((await SharedPreferences.getInstance()).getString(B92FixtureEvidenceCache.storageKey),'{}');
  });
  test('context adapter accepts only fixture-specific pre-match provider reports', () {
    const adapter=B92DiegoContextAdapter();
    final at=kickoff.subtract(const Duration(hours:1));
    final facts=adapter.summarize(fixtureId:1,homeId:10,awayId:20,
      kickoff:kickoff,observedAt:at,kind:DiegoContextKind.availability,rows:[
        {'fixture':{'id':1},'team':{'id':10},'player':{'id':99}},
        {'fixture':{'id':1},'team':{'id':10},'player':{'id':99}},
        {'fixture':{'id':2},'team':{'id':20},'player':{'id':77}},
      ]);
    expect(facts.length,1);expect(facts.single.teamId,10);
    expect(facts.single.statement,startsWith('1 giocatori'));
    expect(facts.single.observedAt,at);expect(facts.single.restHours,isNull);
    expect(adapter.summarize(fixtureId:1,homeId:10,awayId:20,kickoff:kickoff,
      observedAt:kickoff,kind:DiegoContextKind.availability,rows:[]),isEmpty);
    final lineup=adapter.summarize(fixtureId:1,homeId:10,awayId:20,
      kickoff:kickoff,observedAt:at,kind:DiegoContextKind.lineup,rows:[
        {'team':{'id':20},'formation':'4-3-3','startXI':[
          for(var i=1;i<=11;i++) {'player':{'id':i}},
        ]},
      ]);
    expect(lineup.single.statement,contains('4-3-3'));
  });
  test('versioned forecast retains local context evidence and archive count', () async {
    final before=kickoff.subtract(const Duration(hours:1));
    final f=BrainForecast(engine:SmartBetAnalysisEngine.diego,fixtureId:1,
      modelVersion:'v',parameterVersion:'p',market:'1',country:'Italy',league:'League',
      kickoff:kickoff,recordedAt:before,inputsKnownAt:before,probability:.6,
      contextFacts:const ['Provider observation']);
    expect(BrainForecast.fromJson(f.toJson()).contextFacts,f.contextFacts);
    final store=BrainMemoryStore.instance;
    await store.capture(f,observedAt:before);
    final r=await store.inventory(asOf:before);
    expect(r.single.withContext,1);
  });
}
