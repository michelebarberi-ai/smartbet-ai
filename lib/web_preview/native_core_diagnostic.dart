import '../ai/goalvdline_match_engine.dart';
import '../models/goalvdline_match_engine_models.dart';
import '../services/smartbet_match_simulation_service.dart';

/// W16: original B91 pure mathematical cores, fixed fictional input only.
/// No real fixture mapping, calibration, odds, selection, storage or network.
class NativeCoreDiagnostic {
  final GoalVdLineMatchEngineResult diegoCore;
  final SmartBetSimulationResult simulatorCore;
  const NativeCoreDiagnostic(this.diegoCore,this.simulatorCore);
}
NativeCoreDiagnostic runNativeCoreDiagnostic(){
  GoalVdLineTeamState team(int id,String name,double goalsFor,double goalsAgainst)=>
    GoalVdLineTeamState(teamId:id,teamName:name,
      structuralStrength:50,squadStrength:50,attackStrength:50,defenseStrength:50,
      recentFormStrength:50,venueStrength:50,motivationStrength:50,availabilityStrength:85,
      goalsForPerMatch:goalsFor,goalsAgainstPerMatch:goalsAgainst,
      recentGoalsForPerMatch:goalsFor,recentGoalsAgainstPerMatch:goalsAgainst,
      injuredPlayers:0,suspendedPlayers:0,unavailablePlayers:0,contextAdjustment:0,
      lineupAvailable:false,dataConfidence:60);
  final diego=GoalVdLineMatchEngine.simulate(GoalVdLineMatchEngineInput(
    fixtureId:900000001,home:team(900000011,'Demo A',1.4,1.1),
    away:team(900000012,'Demo B',1.1,1.4),competitionWeight:0.7,simulations:1000));
  // Shared Diego xG, not a third independent vote. Fixed demonstration settings.
  final simulator=const SmartBetMatchSimulationService().simulate(
    SmartBetMatchSimulationInput(expectedHomeGoals:diego.expectedHomeGoals,
      expectedAwayGoals:diego.expectedAwayGoals,dataQuality:0.6));
  return NativeCoreDiagnostic(diego,simulator);
}
