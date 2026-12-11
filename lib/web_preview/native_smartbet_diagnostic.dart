import 'native_smartbet/statistics_engine.dart';
import 'native_smartbet/team_analyzer.dart';
import 'native_smartbet/team_form_data.dart';

/// W30A: actual B91 mathematical methods on fixed invented form data.
/// No provider, real fixture selection, official forecast or historical learning.
class NativeSmartBetDiagnostic {
  final int score;
  final Map<String,int> probabilities,goalMarkets;
  final Map<String,double> expectedGoals;
  const NativeSmartBetDiagnostic(this.score,this.probabilities,this.goalMarkets,this.expectedGoals);
}
NativeSmartBetDiagnostic runNativeSmartBetDiagnostic({bool reverse=false}){
  const first=TeamFormData(teamId:900000011,teamName:'Demo A',matchesPlayed:10,
    wins:5,draws:3,losses:2,goalsFor:14,goalsAgainst:11,
    homeWins:3,homeDraws:1,homeLosses:1,awayWins:2,awayDraws:2,awayLosses:1,
    recentResults:['W','D','W','L','D','W','W','D','L','W']);
  const second=TeamFormData(teamId:900000012,teamName:'Demo B',matchesPlayed:10,
    wins:3,draws:4,losses:3,goalsFor:11,goalsAgainst:14,
    homeWins:2,homeDraws:2,homeLosses:1,awayWins:1,awayDraws:2,awayLosses:2,
    recentResults:['D','W','L','D','W','D','L','D','W','L']);
  final home=reverse?second:first,away=reverse?first:second;
  final h=TeamAnalyzer.analyzeFromForm(home,isHome:true);
  final a=TeamAnalyzer.analyzeFromForm(away);
  if(!h.hasEnoughData||!a.hasEnoughData)throw StateError('Insufficient demo input');
  return NativeSmartBetDiagnostic(
    StatisticsEngine.calculateFromTeams(homeTeam:h,awayTeam:a),
    Map.unmodifiable(StatisticsEngine.calculateProbabilities(homeTeam:h,awayTeam:a)),
    Map.unmodifiable(StatisticsEngine.calculateGoalMarketProbabilities(homeForm:home,awayForm:away)),
    Map.unmodifiable(StatisticsEngine.calculateExpectedGoals(homeForm:home,awayForm:away)));
}
