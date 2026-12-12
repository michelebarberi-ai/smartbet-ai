import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_b92_fixture_evidence.dart';
import 'package:smartbet_ai_new/services/goalvdline_brain_memory.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';

final kickoff = DateTime.utc(2025,1,1,12);
final known = kickoff.add(const Duration(hours:3));
Map<String,dynamic> row({String status='FT', int goals=2, bool shots=false}) => {
  'fixture':{'id':1,'date':kickoff.toIso8601String(),'status':{'short':status}},
  'league':{'id':39},
  'teams':{'home':{'id':10},'away':{'id':20}},
  'goals':{'home':goals,'away':1},
  if(shots) 'statistics':[
    {'team':{'id':10},'statistics':[{'type':'Shots on Goal','value':5}]},
    {'team':{'id':20},'statistics':[{'type':'Shots on Goal','value':3}]},
  ],
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('strict FT, actual observed time, no invented shots or unfinished scores',(){
    expect(B92FixtureObservation.parse(row(status:'AET'),known),isNull);
    expect(B92FixtureObservation.parse(row(),kickoff),isNull);
    final o=B92FixtureObservation.parse(row(),known)!;
    expect(o.outcome.knownAt,known);
    expect(o.shots,isNull);
    expect(o.rating.knownAt,known);
  });
  test('later shot detail has its own timestamp, score conflicts exclude data',(){
    final c=B92FixtureEvidenceCache();
    final later=known.add(const Duration(days:1));
    c.ingest([row()],observedAt:known);
    c.ingest([row(shots:true)],observedAt:later);
    expect(c.ratings(39,later).single.knownAt,known);
    expect(c.shotHistory(39,later),isEmpty);
    expect(c.shotHistory(39,later.add(const Duration(seconds:1))).single.knownAt,later);
    c.ingest([row(goals:3)],observedAt:later);
    expect(c.ratings(39,later.add(const Duration(seconds:1))),isEmpty);
    expect(c.shotHistory(39,later.add(const Duration(seconds:1))),isEmpty);
  });
  test('bundle captures and settles real-adapter outcomes without duplicate records',()async{
    SharedPreferences.setMockInitialValues({});
    final store=BrainMemoryStore.instance;
    final before=kickoff.subtract(const Duration(hours:1));
    BrainForecast f(String market)=>BrainForecast(
      engine:SmartBetAnalysisEngine.smartBet,fixtureId:1,modelVersion:'v',
      parameterVersion:'p',market:market,country:'England',league:'League',
      kickoff:kickoff,recordedAt:before,inputsKnownAt:before,probability:.7);
    expect(await store.captureBundle([f('1'),f('OVER 2.5')],observedAt:before),2);
    expect(await store.captureBundle([f('1')],observedAt:before),0);
    final c=B92FixtureEvidenceCache();
    expect(await store.settleBundle(c.ingest([row()],observedAt:known),
      observedAt:known),1);
    final rows=await store.experiences(engine:SmartBetAnalysisEngine.smartBet,
      modelVersion:'v',parameterVersion:'p',asOf:known.add(const Duration(seconds:1)));
    expect(rows.length,2);
    expect(rows.every((r)=>r.occurred),isTrue);
    final later=known.add(const Duration(days:1));
    await store.settleBundle(c.ingest([row(goals:3)],observedAt:later),observedAt:later);
    expect(await store.experiences(engine:SmartBetAnalysisEngine.smartBet,
      modelVersion:'v',parameterVersion:'p',asOf:later.add(const Duration(seconds:1))),isEmpty);
  });
}
