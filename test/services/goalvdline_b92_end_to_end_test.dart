import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/models/match_dossier.dart';
import 'package:smartbet_ai_new/models/goalvdline_match_engine_models.dart';
import 'package:smartbet_ai_new/services/goalvdline_b92_fixture_evidence.dart';
import 'package:smartbet_ai_new/services/goalvdline_b92_research_capture.dart';
import 'package:smartbet_ai_new/services/goalvdline_brain_memory.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/ai/diego_context_candidate.dart';

final kickoff = DateTime.utc(2025,5,1,15);
final before = kickoff.subtract(const Duration(hours:2));
final earlier = before.subtract(const Duration(days:1));

Map<String,dynamic> row(int id, DateTime date, {bool shots=true}) => {
  'fixture':{'id':id,'date':date.toIso8601String(),'status':{'short':'FT'}},
  'league':{'id':39},'teams':{'home':{'id':10},'away':{'id':20}},
  'goals':{'home':2,'away':1},
  if(shots) 'statistics':[
    {'team':{'id':10},'statistics':[{'type':'Shots on Goal','value':6}]},
    {'team':{'id':20},'statistics':[{'type':'Shots on Goal','value':3}]},
  ],
};
MatchModel match()=>MatchModel.fromApi({
  'fixture':{'id':99,'date':kickoff.toIso8601String(),'status':{'short':'NS'}},
  'teams':{'home':{'id':10,'name':'Home'},'away':{'id':20,'name':'Away'}},
  'league':{'id':39,'name':'League','country':'Italy'},
});
MatchDossier dossier()=>MatchDossier(fixtureId:99,homeTeam:'Home',awayTeam:'Away',
  homeTeamId:10,awayTeamId:20,matchDate:kickoff.toIso8601String(),
  competition:'League',competitionId:39,country:'Italy',
  homeCurrentLeague:'League',homeCurrentLeagueId:39,
  awayCurrentLeague:'League',awayCurrentLeagueId:39,
  homeStatistics:const {},awayStatistics:const {},homeForm:const {},awayForm:const {},
  homeVenue:const {},awayVenue:const {},news:const [],injuries:const [],
  suspensions:const [],probableLineups:const [],marketInformation:const [],
  headToHead:const [],dataConfidence:70,preMatchOnly:true,
  researchEvidence:[DiegoContextEvidence(fixtureId:99,teamId:10,
    kind:DiegoContextKind.availability,status:DiegoEvidenceStatus.documented,
    source:'synthetic provider',statement:'One reported absence',
    publishedAt:earlier,observedAt:earlier)]);
GoalVdLineMatchEngineResult native(double xg)=>GoalVdLineMatchEngineResult(
  expectedHomeGoals:xg,expectedAwayGoals:1,homeWinProbability:.5,
  drawProbability:.25,awayWinProbability:.25,over15Probability:.7,
  over25Probability:.5,over35Probability:.3,goalProbability:.5,
  dataConfidence:70,predictionConfidence:60,simulations:20000,exactScores:const []);

List<Map<String,dynamic>> history({bool shots=true})=>[
  for(var i=1;i<=24;i++) row(i,kickoff.subtract(Duration(days:30+i)),shots:shots),
];

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  test('complete prospective cycle, retries use first archived native probabilities',()async{
    final cache=B92FixtureEvidenceCache();
    cache.ingest(history(shots:false),observedAt:earlier);
    var clock=before;
    final capture=GoalVdLineB92ResearchCapture(cache:cache,clock:()=>clock);
    final store=BrainMemoryStore.instance;
    expect(await capture.capture(match:match(),dossier:dossier(),nativeDiego:native(1.7)),14);
    final partial=await store.forecastsForFixture(99,asOf:clock);
    expect(partial.map((f)=>f.engine).toSet().length,2);
    final firstDiego=partial.singleWhere((f)=>f.engine==SmartBetAnalysisEngine.diego&&f.market=='1');
    expect(firstDiego.contextFacts,isNotEmpty);
    cache.ingest(history(),observedAt:before);
    clock=before.add(const Duration(minutes:1));
    expect(await capture.capture(match:match(),dossier:dossier(),nativeDiego:native(3)),14);
    final all=await store.forecastsForFixture(99,asOf:clock);
    expect(all.length,28);
    final originals=all.where((f)=>f.engine!=SmartBetAnalysisEngine.metaAi&&f.market=='1').toList();
    expect(originals.length,3);
    expect(originals.singleWhere((f)=>f.engine==SmartBetAnalysisEngine.diego).probability,
      firstDiego.probability);
    final meta=all.singleWhere((f)=>f.engine==SmartBetAnalysisEngine.metaAi&&f.market=='1');
    expect(meta.probability,closeTo(originals.fold<double>(0,(s,f)=>s+f.probability)/3,1e-12));
    expect(meta.reviewStatus,isNotNull);
    expect(meta.reviewStatus,isNot('research'));
    expect(await capture.capture(match:match(),dossier:dossier(),nativeDiego:native(4)),0);
    clock=kickoff.add(const Duration(hours:3));
    final outcomes=cache.ingest([row(99,kickoff)],observedAt:clock);
    expect(await store.settleBundle(outcomes,observedAt:clock),1);
    final inventory=await store.inventory(asOf:clock.add(const Duration(seconds:1)));
    expect(inventory.length,28);
    expect(inventory.every((r)=>r.resolved==1&&r.brier!=null),isTrue);
    expect(inventory.where((r)=>r.engine==SmartBetAnalysisEngine.metaAi)
      .every((r)=>r.abstained==1),isTrue);
    expect(await capture.capture(match:match(),dossier:dossier(),nativeDiego:native(1.7)),0);
  });
  test('insufficient evidence records Diego only, no invented sibling or Meta',()async{
    final c=GoalVdLineB92ResearchCapture(cache:B92FixtureEvidenceCache(),clock:()=>before);
    expect(await c.capture(match:match(),dossier:dossier(),nativeDiego:native(1.7)),7);
    final rows=await BrainMemoryStore.instance.forecastsForFixture(99,asOf:before);
    expect(rows.length,7);
    expect(rows.every((f)=>f.engine==SmartBetAnalysisEngine.diego),isTrue);
  });
}
