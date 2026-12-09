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
}
