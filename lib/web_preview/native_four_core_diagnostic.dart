import 'dart:convert';
import 'synthetic_engine_exchange.dart';
import 'native_smartbet/statistics_engine.dart';
import 'native_smartbet/team_analyzer.dart';
import '../models/analysis_result.dart';
import 'native_smartbet/team_form_data.dart';
import 'native_smartbet/meta_shadow_core.dart';
import '../ai/goalvdline_match_engine.dart';
import '../models/goalvdline_match_engine_models.dart';
import '../services/smartbet_match_simulation_service.dart';

/// W30B: browser-safe composition adapted from W24A on fixed fictional fixtures.
/// No provider, real fixture IDs, historical store or full orchestration.
class NativeFourCoreDiagnostic {
  final int fixtureId;
  final Map<String,double> smartBet, diego, simulator;
  final GoalVdLineFourthBrainReport meta;
  const NativeFourCoreDiagnostic(this.fixtureId,this.smartBet,this.diego,this.simulator,this.meta);
}
NativeFourCoreDiagnostic runNativeFourCoreDiagnostic({required bool reverse,required DateTime asOf}){
  const first=TeamFormData(teamId:900000011,teamName:'Demo A',matchesPlayed:10,
    wins:5,draws:3,losses:2,goalsFor:14,goalsAgainst:11,
    homeWins:3,homeDraws:1,homeLosses:1,awayWins:2,awayDraws:2,awayLosses:1,
    recentResults:['W','D','W','L','D','W','W','D','L','W']);
  const second=TeamFormData(teamId:900000012,teamName:'Demo B',matchesPlayed:10,
    wins:3,draws:4,losses:3,goalsFor:11,goalsAgainst:14,
    homeWins:2,homeDraws:2,homeLosses:1,awayWins:1,awayDraws:2,awayLosses:2,
    recentResults:['D','W','L','D','W','D','L','D','W','L']);
  final home=reverse?second:first, away=reverse?first:second;
  final fixtureId=reverse?900000002:900000001;
  final kickoff=DateTime.utc(2030,1,2);
  if(!asOf.isBefore(kickoff))throw ArgumentError('Synthetic fixture already started');
  final h=TeamAnalyzer.analyzeFromForm(home,isHome:true);
  final a=TeamAnalyzer.analyzeFromForm(away);
  if(!h.hasEnoughData||!a.hasEnoughData)throw StateError('Insufficient synthetic form');
  final p=StatisticsEngine.calculateProbabilities(homeTeam:h,awayTeam:a);
  final g=StatisticsEngine.calculateGoalMarketProbabilities(homeForm:home,awayForm:away);
  final xg=StatisticsEngine.calculateExpectedGoals(homeForm:home,awayForm:away);
  final smart=AnalysisResult(smartScore:StatisticsEngine.calculateFromTeams(homeTeam:h,awayTeam:a),
    homeProbability:p['home']!,drawProbability:p['draw']!,awayProbability:p['away']!,
    over15Probability:g['over15']!,under15Probability:g['under15']!,
    over25Probability:g['over25']!,under25Probability:g['under25']!,
    goalProbability:g['goal']!,noGoalProbability:g['noGoal']!,
    expectedHomeGoals:xg['home']!,expectedAwayGoals:xg['away']!,
    prediction:'',valueBet:'',risk:'',explanation:'Synthetic diagnostic only');
  GoalVdLineTeamState state(TeamFormData f)=>GoalVdLineTeamState(
    teamId:f.teamId,teamName:f.teamName,structuralStrength:50,squadStrength:50,
    attackStrength:50,defenseStrength:50,recentFormStrength:50,venueStrength:50,
    motivationStrength:50,availabilityStrength:85,goalsForPerMatch:f.goalsPerMatch,
    goalsAgainstPerMatch:f.concededPerMatch,recentGoalsForPerMatch:f.goalsPerMatch,
    recentGoalsAgainstPerMatch:f.concededPerMatch,injuredPlayers:0,suspendedPlayers:0,
    unavailablePlayers:0,contextAdjustment:0,lineupAvailable:false,dataConfidence:60);
  final d=GoalVdLineMatchEngine.simulate(GoalVdLineMatchEngineInput(
    fixtureId:fixtureId,home:state(home),away:state(away),competitionWeight:0.7,simulations:1000));
  final sim=const SmartBetMatchSimulationService().simulate(SmartBetMatchSimulationInput(
    expectedHomeGoals:d.expectedHomeGoals,expectedAwayGoals:d.expectedAwayGoals,dataQuality:0.6));
  final smartMarkets=Map<String,double>.unmodifiable(
    GoalVdLineFourthBrainService.smartBetMarkets(smart,expanded:true));
  final diego=Map<String,double>.unmodifiable({
    '1':d.homeWinProbability,'X':d.drawProbability,'2':d.awayWinProbability,
    '1X':d.homeWinProbability+d.drawProbability,
    'X2':d.drawProbability+d.awayWinProbability,
    '12':d.homeWinProbability+d.awayWinProbability,
    'OVER 1.5':d.over15Probability,'UNDER 1.5':d.under15Probability,
    'OVER 2.5':d.over25Probability,'UNDER 2.5':d.under25Probability,
    'GOAL':d.goalProbability,'NO GOAL':d.noGoalProbability,
  });
  final simulator=Map<String,double>.unmodifiable(sim.marketProbabilities);
  final meta=const GoalVdLineFourthBrainService().evaluate(fixtureId:fixtureId,
    country:'Demo',league:'Demo',kickoffAt:kickoff,asOf:asOf,
    smartBet:smartMarkets,diego:diego,simulator:simulator,
    simulatorInputSource:'diego',expanded:true);
  return NativeFourCoreDiagnostic(fixtureId,smartMarkets,diego,simulator,meta);
}

/// W30C: validate the calculated outputs, never use the invented UI vector.
/// This format is deliberately limited to the two synthetic fixtures.
SyntheticEngineExchange validateNativeFourCoreDiagnostic(NativeFourCoreDiagnostic result){
  final at=result.meta.evaluatedAt;
  if(result.meta.fixtureId!=result.fixtureId||
      result.meta.forecasts.length!=SyntheticEngineExchange.markets.length||
      result.meta.forecasts.any((f)=>f.allowedForLiveSelection||f.evidenceQualified||
        f.simulatorInputSource!='diego')){
    throw const FormatException('Invalid native diagnostic provenance');
  }
  Map<String,double> common(Map<String,double> row)=>{
    for(final market in SyntheticEngineExchange.markets)market:row[market]!,
  };
  return SyntheticEngineExchange.decode(jsonEncode({
    'schema':SyntheticEngineExchange.schema,'source':'synthetic-only',
    'fixtureId':result.fixtureId,'asOf':at.toIso8601String(),
    'simulatorInputSource':'diego','allowedForLiveSelection':false,'evidenceQualified':false,
    'values':{'smartBet':common(result.smartBet),'diego':common(result.diego),
      'simulator':common(result.simulator),
      'meta':{for(final f in result.meta.forecasts)f.market:f.probability}},
  }),expectedFixtureId:result.fixtureId,expectedAsOf:at);
}
