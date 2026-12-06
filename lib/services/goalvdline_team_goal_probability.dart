import 'dart:math' as math;

/// Poisson marginal for goals by ONE team, without truncating the other
/// team's score. Null means missing or invalid xG, not a 0% prediction.
class GoalVdLineTeamGoalProbability {
  const GoalVdLineTeamGoalProbability._();
  static double? atLeast(double lambda,int goals){
    if(!lambda.isFinite || lambda<0 || lambda>12 || goals<1 || goals>3)return null;
    var term=math.exp(-lambda),below=term;
    for(var i=1;i<goals;i++){term*=lambda/i;below+=term;}
    return (1-below).clamp(0.0,1.0).toDouble();
  }
  static const markets=['CASA SEGNA','OSPITE SEGNA','CASA 2+ GOL',
    'OSPITE 2+ GOL','CASA 3+ GOL','OSPITE 3+ GOL'];
  static double? forMarket(String market,{required double home,required double away}){
    // The existing sporting engines use positive xG as availability signal.
    if (!home.isFinite || !away.isFinite || home <= 0 || away <= 0 ||
        home > 12 || away > 12) return null;
    final index=markets.indexOf(market.trim().toUpperCase());
    if(index<0)return null;
    return atLeast(index.isEven?home:away,index~/2+1);
  }
}
