import 'dart:convert';
import 'package:smartbet_ai_new/web_preview/native_four_core_diagnostic.dart';
import 'package:smartbet_ai_new/web_preview/native_smartbet/meta_shadow_core.dart' as shadow;
import 'package:smartbet_ai_new/web_preview/native_smartbet_diagnostic.dart';
import 'package:smartbet_ai_new/web_preview/synthetic_engine_exchange.dart';
import '../support/web_synthetic_pipeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/ai/statistics_engine.dart';
import 'package:smartbet_ai_new/ai/team_analyzer.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/services/team_form_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_fourth_brain_service.dart';
import 'package:smartbet_ai_new/web_preview/native_core_diagnostic.dart';

/// Test-only composition of unmodified B91 methods. Do not bundle the
/// SmartCore/Meta orchestration into the minimal browser build yet.
/// All form data, timestamps and identifiers are invented. No clients,
/// provider calls, historical writes, odds, or official selections.
void main(){
  test('W16B original statistical and ensemble methods compose offline',(){
    const home=TeamFormData(teamId:900000011,teamName:'Demo A',matchesPlayed:10,
      wins:5,draws:3,losses:2,goalsFor:14,goalsAgainst:11,
      homeWins:3,homeDraws:1,homeLosses:1,awayWins:2,awayDraws:2,awayLosses:1,
      recentResults:['W','D','W','L','D','W','W','D','L','W']);
    const away=TeamFormData(teamId:900000012,teamName:'Demo B',matchesPlayed:10,
      wins:3,draws:4,losses:3,goalsFor:11,goalsAgainst:14,
      homeWins:2,homeDraws:2,homeLosses:1,awayWins:1,awayDraws:2,awayLosses:2,
      recentResults:['D','W','L','D','W','D','L','D','W','L']);
    final h=TeamAnalyzer.analyzeFromForm(home,isHome:true);
    final a=TeamAnalyzer.analyzeFromForm(away);
    expect(h.hasEnoughData&&a.hasEnoughData,isTrue);
    final p=StatisticsEngine.calculateProbabilities(homeTeam:h,awayTeam:a);
    final score=StatisticsEngine.calculateFromTeams(homeTeam:h,awayTeam:a);
    final g=StatisticsEngine.calculateGoalMarketProbabilities(homeForm:home,awayForm:away);
    final xg=StatisticsEngine.calculateExpectedGoals(homeForm:home,awayForm:away);
    final smart=AnalysisResult(smartScore:score,homeProbability:p['home']!,
      drawProbability:p['draw']!,awayProbability:p['away']!,
      over15Probability:g['over15']!,under15Probability:g['under15']!,
      over25Probability:g['over25']!,under25Probability:g['under25']!,
      goalProbability:g['goal']!,noGoalProbability:g['noGoal']!,
      expectedHomeGoals:xg['home']!,expectedAwayGoals:xg['away']!,
      prediction:'',valueBet:'',risk:'',explanation:'Synthetic diagnostic only');
    final smartMarkets=GoalVdLineFourthBrainService.smartBetMarkets(smart);
    final d=runNativeCoreDiagnostic();
    final diego={'1':d.diegoCore.homeWinProbability,'X':d.diegoCore.drawProbability,
      '2':d.diegoCore.awayWinProbability};
    final simulator=d.simulatorCore.marketProbabilities;
    const meta=GoalVdLineFourthBrainService();
    final kickoff=DateTime.utc(2030,1,2);
    GoalVdLineFourthBrainReport evaluate(DateTime at, Map<String,double> primary)=>
      meta.evaluate(fixtureId:900000001,country:'Demo',league:'Demo',
        kickoffAt:kickoff,asOf:at,smartBet:primary,diego:diego,
        simulator:simulator,simulatorInputSource:'diego');
    expect(smartMarkets.keys,containsAll(['1','X','2']));
    final before=kickoff.subtract(const Duration(hours:1));
    final report=evaluate(before,smartMarkets);
    expect(report.forecasts.map((f)=>f.market).toSet(),{'1','X','2'});
    for(final f in report.forecasts){
      expect(f.smartBetWeight,closeTo(0.5,1e-10));
      expect(f.diegoWeight,closeTo(0.375,1e-10));
      expect(f.simulatorWeight,closeTo(0.125,1e-10));
      expect(f.simulatorInputSource,'diego');
      expect(f.allowedForLiveSelection,isFalse);
      expect(f.evidenceQualified,isFalse);
      expect(f.probability.isFinite,isTrue);
    }
    expect(report.forecasts.fold<double>(0,(sum,f)=>sum+f.probability),closeTo(1,1e-8));
    expect(evaluate(kickoff,smartMarkets).forecasts,isEmpty);
    expect(evaluate(before,{}).forecasts,isEmpty);
  });

  test('W24A original cores compose on two fictional fixtures and 12 common markets',(){
    final at=DateTime.utc(2030,1,1);
    final first=runSyntheticPipeline(reverse:false,asOf:at);
    final second=runSyntheticPipeline(reverse:true,asOf:at);
    expect(first.fixtureId,isNot(second.fixtureId));
    final repeat=runSyntheticPipeline(reverse:false,asOf:at);
    expect(repeat.smartBet,first.smartBet);
    expect(repeat.diego,first.diego);
    expect(repeat.simulator,first.simulator);
    const markets={'1','X','2','1X','X2','12','OVER 1.5','UNDER 1.5',
      'OVER 2.5','UNDER 2.5','GOAL','NO GOAL'};
    for(final result in [first,second]){
      expect(result.meta.fixtureId,result.fixtureId);
      expect(result.meta.forecasts.map((f)=>f.market).toSet(),markets);
      for(final values in [result.smartBet,result.diego,result.simulator]){
        expect(values.keys,containsAll(markets));
        expect(values['1']!+values['X']!+values['2']!,closeTo(1,1e-8));
        for(final pair in [['GOAL','NO GOAL'],['OVER 1.5','UNDER 1.5'],['OVER 2.5','UNDER 2.5']]){
          expect(values[pair[0]]!+values[pair[1]]!,closeTo(1,1e-8));
        }
      }
      final combined={for(final f in result.meta.forecasts) f.market:f.probability};
      expect(combined['1']!+combined['X']!+combined['2']!,closeTo(1,1e-8));
      for(final f in result.meta.forecasts){
        expect(f.probability,closeTo(result.smartBet[f.market]!*.5+
          result.diego[f.market]!*.375+result.simulator[f.market]!*.125,1e-8));
        expect(f.simulatorInputSource,'diego');
        expect(f.allowedForLiveSelection,isFalse);
        expect(f.evidenceQualified,isFalse);
      }
    }
    expect(()=>runSyntheticPipeline(reverse:false,asOf:DateTime.utc(2030,1,2)),throwsArgumentError);
  });

  test('W24B serialize original synthetic pipeline and reject invalid exchanges',(){
    final at=DateTime.utc(2030,1,1);
    final native=runSyntheticPipeline(reverse:false,asOf:at);
    Map<String,dynamic> envelope()=> {
      'schema':SyntheticEngineExchange.schema,'source':'synthetic-only',
      'fixtureId':native.fixtureId,'asOf':at.toIso8601String(),
      'simulatorInputSource':'diego','allowedForLiveSelection':false,
      'evidenceQualified':false,
      'values':<String,Map<String,double>>{
        'smartBet':{for(final m in SyntheticEngineExchange.markets)m:native.smartBet[m]!},
        'diego':{for(final m in SyntheticEngineExchange.markets)m:native.diego[m]!},
        'simulator':{for(final m in SyntheticEngineExchange.markets)m:native.simulator[m]!},
        'meta':{for(final f in native.meta.forecasts)f.market:f.probability},
      },
    };
    SyntheticEngineExchange read(Map<String,dynamic> data)=>SyntheticEngineExchange.decode(
      jsonEncode(data),expectedFixtureId:native.fixtureId,expectedAsOf:at);
    final packet=read(envelope());
    expect(packet.fixtureId,native.fixtureId);
    expect(packet.values['meta']!['1'],native.meta.forecasts.firstWhere((f)=>f.market=='1').probability);
    expect(packet.allowedForLiveSelection,isFalse);
    expect(packet.evidenceQualified,isFalse);
    expect(()=>packet.values['meta']!['1']=0,throwsUnsupportedError);
    for(final field in ['source','schema','simulatorInputSource','fixtureId','asOf']){
      final broken=envelope()..[field]='bad';
      expect(()=>read(broken),throwsFormatException);
    }
    expect(()=>read(envelope()..['allowedForLiveSelection']=true),throwsFormatException);
    expect(()=>read(envelope()..['evidenceQualified']=true),throwsFormatException);
    final broken=envelope();
    (broken['values'] as Map<String,Map<String,double>>)['meta']!['1']=1;
    expect(()=>read(broken),throwsFormatException);
    final missing=envelope();
    (missing['values'] as Map<String,Map<String,double>>)['diego']!.remove('X');
    expect(()=>read(missing),throwsFormatException);
  });
  test('W30A isolated SmartBet mathematics matches original B91 on both demo fixtures',(){
    for(final reverse in [false,true]){
      final actual=runNativeSmartBetDiagnostic(reverse:reverse);
      final original=runSyntheticPipeline(reverse:reverse,asOf:DateTime.utc(2030,1,1));
      for(final entry in const {'home':'1','draw':'X','away':'2'}.entries){
        expect(actual.probabilities[entry.key]!/100,closeTo(original.smartBet[entry.value]!,1e-10));
      }
      for(final entry in const {'over15':'OVER 1.5','under15':'UNDER 1.5',
        'over25':'OVER 2.5','under25':'UNDER 2.5','goal':'GOAL','noGoal':'NO GOAL'}.entries){
        expect(actual.goalMarkets[entry.key]!/100,closeTo(original.smartBet[entry.value]!,1e-10));
      }
      expect(actual.score,inInclusiveRange(1,99));
      expect(actual.expectedGoals['total'],closeTo(actual.expectedGoals['home']!+actual.expectedGoals['away']!,1e-10));
    }
  });
  test('W30B isolated four-core composition matches B91 no-history forecasts',(){
    final at=DateTime.utc(2030,1,1);
    for(final reverse in [false,true]){
      final actual=runNativeFourCoreDiagnostic(reverse:reverse,asOf:at);
      final original=runSyntheticPipeline(reverse:reverse,asOf:at);
      expect(actual.fixtureId,original.fixtureId);
      expect(actual.smartBet,original.smartBet);
      expect(actual.diego,original.diego);
      expect(actual.simulator,original.simulator);
      expect(actual.meta.forecasts.length,12);
      for(final f in actual.meta.forecasts){
        final expected=original.meta.forecasts.singleWhere((x)=>x.market==f.market);
        expect(f.probability,closeTo(expected.probability,1e-10));
        expect(f.smartBetWeight,expected.smartBetWeight);
        expect(f.diegoWeight,expected.diegoWeight);
        expect(f.simulatorWeight,expected.simulatorWeight);
        expect(f.disagreementPoints,closeTo(expected.disagreementPoints,1e-10));
        expect(f.status.name,expected.status.name);
        expect(f.evidenceQualified,isFalse);
        expect(f.allowedForLiveSelection,isFalse);
      }
    }
    expect(()=>runNativeFourCoreDiagnostic(reverse:false,asOf:DateTime.utc(2030,1,2)),throwsArgumentError);
  });
  test('W30B shadow core refuses missing primary and does not count unproven simulator',(){
    final at=DateTime.utc(2030,1,1),kickoff=DateTime.utc(2030,1,2);
    final core=const shadow.GoalVdLineFourthBrainService();
    final a=core.evaluate(fixtureId:900000001,country:'Demo',league:'Demo',
      kickoffAt:kickoff,asOf:at,smartBet:{'1':.6,'X':.2},diego:{'1':.3},
      simulator:{'1':.9},simulatorInputSource:'unknown',expanded:true);
    expect(a.forecasts.length,1);
    final f=a.forecasts.single;
    expect(f.market,'1');expect(f.probability,closeTo(.45,1e-10));
    expect(f.simulatorWeight,0);expect(f.status,shadow.GoalVdLineFourthBrainStatus.divergentShadow);
    expect(f.allowedForLiveSelection,isFalse);
  });
  test('W30C validated exchange contains only calculated B91 diagnostic outputs',(){
    for(final reverse in [false,true]){
      final result=runNativeFourCoreDiagnostic(reverse:reverse,asOf:DateTime.utc(2030,1,1));
      final packet=validateNativeFourCoreDiagnostic(result);
      expect(packet.fixtureId,result.fixtureId);
      expect(packet.allowedForLiveSelection,isFalse);
      expect(packet.evidenceQualified,isFalse);
      for(final market in SyntheticEngineExchange.markets){
        expect(packet.values['smartBet']![market],result.smartBet[market]);
        expect(packet.values['diego']![market],result.diego[market]);
        expect(packet.values['simulator']![market],result.simulator[market]);
        expect(packet.values['meta']![market],result.meta.forecasts.singleWhere((f)=>f.market==market).probability);
      }
    }
  });
}
