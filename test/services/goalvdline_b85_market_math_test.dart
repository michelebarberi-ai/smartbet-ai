import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_team_goal_probability.dart';
import 'package:smartbet_ai_new/services/smartbet_european_handicap_service.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_market_settlement.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_goal_catalog.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_result_service.dart';

void main(){
  SmartBetAnalysisSettlement settle(String m,int h,int a)=>
    SmartBetAnalysisMarketSettlement.evaluate(market:m,homeGoals:h,awayGoals:a);
  test('team goal marginals are exact and independent of other team xG',(){
    for(final l in [.1,1.0,2.0,6.0,12.0]){
      final zero=math.exp(-l);
      expect(GoalVdLineTeamGoalProbability.atLeast(l,1),closeTo(1-zero,1e-12));
      expect(GoalVdLineTeamGoalProbability.atLeast(l,2),closeTo(1-zero*(1+l),1e-12));
      expect(GoalVdLineTeamGoalProbability.atLeast(l,3),closeTo(1-zero*(1+l+l*l/2),1e-12));
    }
    final a=GoalVdLineTeamGoalProbability.forMarket('CASA 2+ GOL',home:2,away:.2);
    final b=GoalVdLineTeamGoalProbability.forMarket('CASA 2+ GOL',home:2,away:12);
    expect(a,b);
    expect(GoalVdLineTeamGoalProbability.forMarket('OSPITE SEGNA',home:2,away:0),isNull);
    expect(GoalVdLineTeamGoalProbability.atLeast(double.nan,1),isNull);
  });
  test('European handicap is a three-way partition, no Asian push',(){
    for(var line=-5;line<=5;line++){
      final p=SmartBetEuropeanHandicapService.evaluate(expectedHomeGoals:2,
        expectedAwayGoals:1,homeHandicap:line);
      expect(p.home+p.draw+p.away,closeTo(1,1e-12));
      for(var h=0;h<5;h++)for(var a=0;a<5;a++){
        final hits=['1','X','2'].where((s)=>settle('HCP EURO CASA $line $s',h,a)
          ==SmartBetAnalysisSettlement.correct).toList();
        expect(hits,hasLength(1));
      }
    }
    expect(settle('HCP EURO CASA -1 X',2,1),SmartBetAnalysisSettlement.correct);
    expect(settle('HCP EURO CASA -1 1',2,1),SmartBetAnalysisSettlement.wrong);
  });
  test('team multigol needs FT only; period markets still require HT',(){
    const svc=GoalVdLineExtraMarketResultService();
    const score=GoalVdLineVerifiedExtraOutcome(homeAtFullTime:2,awayAtFullTime:0);
    expect(svc.evaluate(market:'MULTIGOL CASA 1-2',verified:score),GoalVdLineExtraSettlement.correct);
    expect(svc.evaluate(market:'MULTIGOL OSPITE 1-2',verified:score),GoalVdLineExtraSettlement.wrong);
    expect(svc.evaluate(market:'MULTIGOL 1T 1-2',verified:score),GoalVdLineExtraSettlement.unsupported);
    expect(svc.evaluate(market:'HTFT 1/1',verified:score),GoalVdLineExtraSettlement.unsupported);
  });
  test('HTFT remains a joint probability, nine outcomes sum to one',(){
    final names=GoalVdLineExtraGoalCatalog.comboTempi.take(9).toList();
    for(final pair in [(0.2,0.2),(1.6,1.0),(6.0,6.0)]){
      final p=GoalVdLineExtraGoalCatalog.scenarios(home:pair.$1,away:pair.$2,markets:names);
      expect(p.values.fold<double>(0,(sum,x)=>sum+x!),closeTo(100,1e-7));
    }
  });
  test('unknown combo legs never create a false verified outcome',(){
    for(final market in ['1 + MERCATO FUTURO','MERCATO FUTURO + 1']){
      expect(settle(market,0,1),SmartBetAnalysisSettlement.unsupported);
    }
    expect(settle('1 + O1.5',0,1),SmartBetAnalysisSettlement.wrong);
  });
  test('canonical exact score uses actual score, no unsupported player inference',(){
    expect(settle('Risultato esatto 2-1',2,1),SmartBetAnalysisSettlement.correct);
    expect(settle('Risultato esatto 2 : 1',2,1),SmartBetAnalysisSettlement.correct);
    expect(settle('Risultato esatto 1-1',2,1),SmartBetAnalysisSettlement.wrong);
    expect(settle('Marcatore o sostituto Rossi',2,1),SmartBetAnalysisSettlement.unsupported);
  });
}
