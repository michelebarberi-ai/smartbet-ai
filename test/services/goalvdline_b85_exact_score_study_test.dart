import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/services/goalvdline_exact_score_study.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  final k=DateTime.utc(2026,12,5,20),saved=DateTime.utc(2026,12,5,16);
  const model=GoalVdLineExactScoreModel(1.7,.8,'xg');
  const analysis=AnalysisResult(smartScore:82,homeProbability:54,drawProbability:24,
    awayProbability:22,goalProbability:62,noGoalProbability:38,over25Probability:57,
    under25Probability:43,over15Probability:80,under15Probability:20,
    expectedHomeGoals:1.7,expectedAwayGoals:.8,dataConfidence:78,
    prediction:'1',valueBet:'',risk:'',explanation:'Test');
  final match=MatchModel(fixtureId:9,homeTeamId:1,awayTeamId:2,
    homeTeam:'Casa',awayTeam:'Ospite',league:'Serie A',leagueId:135,
    country:'Italia',countryCode:'IT',date:k.toIso8601String(),statusShort:'NS',
    leagueType:'domestic',isEuropeanCup:false,isFriendly:false,isNational:false,
    aiWeight:.8,smartScore:0,homeWin:0,draw:0,awayWin:0,valueBet:'',odd:0);
  SmartBetAnalysisRecord result(int h,int a,DateTime known)=>SmartBetAnalysisRecord(
    engine:SmartBetAnalysisEngine.smartBet,fixtureId:9,homeTeam:'Casa',awayTeam:'Ospite',
    league:'Serie A',country:'Italia',matchDate:k,market:'1',probability:.6,
    smartScore:82,confidence:null,classification:null,qualified:null,sources:[],
    prospectiveEligible:true,status:h>a?SmartBetAnalysisStatus.correct:SmartBetAnalysisStatus.wrong,
    actualHomeGoals:h,actualAwayGoals:a,firstSeenAt:saved,lastSeenAt:saved,resolvedAt:known);
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  test('exact distribution uses original mass, including unlisted scores',(){
    expect(model.probability(0,0),closeTo(math.exp(-2.5),1e-12));
    expect(model.probability(1,0),closeTo(1.7*math.exp(-2.5),1e-12));
    expect(model.topThree().first.label,'1-0');
    expect(model.topThree().map((p)=>p.label).toSet(),hasLength(3));
    expect(model.topThree().fold<double>(0,(s,p)=>s+p.probability),lessThan(1));
    expect(const GoalVdLineExactScoreModel(12,12,'xg').topThree().first.homeGoals,greaterThan(8));
  });
  test('archive immutable; scores require matching verified result and cutoff',()async{
    final study=GoalVdLineExactScoreStudy();
    await study.capture(match,analysis,recordedAt:k.add(const Duration(seconds:1)));
    expect(await study.read(),isEmpty);
    await study.capture(match,analysis,recordedAt:saved);
    await study.capture(match,analysis,recordedAt:saved.add(const Duration(hours:1)));
    final rows=await study.read();
    expect(rows,hasLength(1));expect(rows.single.recordedAt,saved);
    final known=k.add(const Duration(hours:3));
    expect(study.evaluate(snapshots:rows,outcomes:[result(1,0,known)],asOf:known),isEmpty);
    final reports=study.evaluate(snapshots:rows,outcomes:[result(1,0,known)],
      asOf:known.add(const Duration(seconds:1)));
    expect(reports.single.topOne,1);expect(reports.single.topThree,1);
    expect(reports.single.logLoss,closeTo(-math.log(model.probability(1,0)),1e-12));
    expect(study.evaluate(snapshots:rows,outcomes:[result(1,0,known),result(2,0,known)],
      asOf:known.add(const Duration(seconds:1))),isEmpty);
  });
}
