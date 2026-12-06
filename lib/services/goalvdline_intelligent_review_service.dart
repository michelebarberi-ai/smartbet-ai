import 'goalvdline_native_forecast_study.dart';
import 'personal_coupon_store.dart';
import 'personal_coupon_review_service.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

class GoalVdLineReviewedForecast {
  final String market, provenance;
  final SmartBetAnalysisEngine engine;
  final double probability;
  final DateTime recordedAt;
  final bool? hit;
  const GoalVdLineReviewedForecast({required this.market,required this.provenance,
    required this.engine,required this.probability,required this.recordedAt,required this.hit});
  double? get squaredError => hit==null?null:
    (probability-(hit!?1.0:0.0))*(probability-(hit!?1.0:0.0));
}

class GoalVdLineIntelligentReview {
  final PersonalPickReviewStatus selectedStatus,originalStatus;
  final bool manual,conflictingScore,preMatchSaved;
  final double? savedProbability,savedSquaredError;
  final List<GoalVdLineReviewedForecast> sameMarket,otherMarkets;
  const GoalVdLineIntelligentReview({required this.selectedStatus,
    required this.originalStatus,required this.manual,required this.conflictingScore,
    required this.preMatchSaved,required this.savedProbability,
    required this.savedSquaredError,required this.sameMarket,required this.otherMarkets});
}

/// Read-only review. Native model estimates are not equivalent to official
/// selections; never infer missing estimates or reuse post-event forecasts.
/// Alternatives are descriptive counterfactual outcomes, not recommendations.
class GoalVdLineIntelligentReviewService {
  const GoalVdLineIntelligentReviewService();
  GoalVdLineIntelligentReview review({
    required PersonalSelection pick,required Iterable<GoalVdLineNativeForecast> forecasts,
    required Iterable<SmartBetAnalysisRecord> history,required DateTime asOf}){
    const svc=PersonalCouponReviewService();
    final id=int.tryParse(pick.fixtureId);
    final kickoff=pick.kickoffAt?.toUtc();
    final records=history.where((r)=>id!=null && r.fixtureId==id &&
      r.outcomeKnownBy!=null && !r.outcomeKnownBy!.isAfter(asOf) &&
      (kickoff==null || r.matchDate==kickoff) &&
      (pick.country?.trim().isNotEmpty!=true || r.country.trim()==pick.country!.trim()) &&
      (pick.league?.trim().isNotEmpty!=true || r.league.trim()==pick.league!.trim())).toList();
    final savedBefore=kickoff!=null && pick.capturedAt.isBefore(kickoff) && !pick.capturedAt.isAfter(asOf);
    final original=pick.withChosenMarket(pick.market);
    final storedScore=svc.verifiedScore(pick,const []);
    final verified=storedScore!=null && !storedScore.verifiedAt.isAfter(asOf) &&
      (kickoff==null || storedScore.verifiedAt.isAfter(kickoff)) ? storedScore:null;
    final scorePairs=<(int,int)>{};
    if(verified!=null)scorePairs.add((verified.homeGoals,verified.awayGoals));
    for(final r in records){
      if(r.actualHomeGoals!=null && r.actualAwayGoals!=null &&
        r.actualHomeGoals!>=0 && r.actualAwayGoals!>=0 &&
        r.outcomeKnownBy!.isAfter(r.matchDate) &&
        r.status!=SmartBetAnalysisStatus.pending &&
        (kickoff==null || r.matchDate==kickoff)){
        scorePairs.add((r.actualHomeGoals!,r.actualAwayGoals!));
      }
    }
    final conflict=scorePairs.length>1;
    final eligibleScores=records.where((r)=>r.actualHomeGoals!=null &&
      r.actualAwayGoals!=null && r.actualHomeGoals!>=0 && r.actualAwayGoals!>=0 &&
      r.outcomeKnownBy!.isAfter(r.matchDate) &&
      r.status!=SmartBetAnalysisStatus.pending).toList()
      ..sort((a,b)=>a.outcomeKnownBy!.compareTo(b.outcomeKnownBy!));
    final first=eligibleScores.isEmpty?null:eligibleScores.first;
    final score=conflict?null:verified??(first==null?null:PersonalVerifiedScore(
      homeGoals:first.actualHomeGoals!,awayGoals:first.actualAwayGoals!,verifiedAt:first.outcomeKnownBy!));
    PersonalPickReviewStatus status(PersonalSelection s){
      if(conflict)return PersonalPickReviewStatus.disputed;
      if(score==null || score.verifiedAt.isAfter(asOf) ||
        (kickoff!=null && !score.verifiedAt.isAfter(kickoff)))return PersonalPickReviewStatus.pending;
      return svc.review(s.withVerifiedScore(score),const []).status;
    }
    final originalStatus=status(original),selectedStatus=status(pick);
    final p=pick.probability;
    final savedP=savedBefore && p!=null && p.isFinite && p>=0 && p<=100?p/100:null;
    final y=originalStatus==PersonalPickReviewStatus.correct?1.0:
      originalStatus==PersonalPickReviewStatus.wrong?0.0:null;
    final error=savedP==null||y==null?null:(savedP-y)*(savedP-y);
    final same=<GoalVdLineReviewedForecast>[],others=<GoalVdLineReviewedForecast>[];
    final unique=<String,GoalVdLineNativeForecast>{};
    final disputed=<String>{};
    if(savedBefore && !conflict){
      for(final f in forecasts){
        if(!f.valid || f.fixtureId!=id || f.kickoff!=kickoff ||
          f.recordedAt.isAfter(pick.capturedAt) || f.recordedAt.isAfter(asOf) ||
          (pick.country?.trim().isNotEmpty==true && pick.country!.trim()!=f.country.trim()) ||
          (pick.league?.trim().isNotEmpty==true && pick.league!.trim()!=f.league.trim()))continue;
        final old=unique[f.key];
        if(old!=null && (old.probability!=f.probability ||
          old.recordedAt!=f.recordedAt || old.provenance!=f.provenance))disputed.add(f.key);
        unique.putIfAbsent(f.key,()=>f);
      }
    }
    final market=normalizeAnalysisMarket(pick.market);
    for(final f in unique.values){
      if(disputed.contains(f.key))continue;
      final settled=score==null?SmartBetAnalysisSettlement.unsupported:
        SmartBetAnalysisMarketSettlement.evaluate(market:f.market,
          homeGoals:score.homeGoals,awayGoals:score.awayGoals);
      final result=GoalVdLineReviewedForecast(market:f.market,provenance:f.provenance,
        engine:f.engine,probability:f.probability,recordedAt:f.recordedAt,
        hit:settled==SmartBetAnalysisSettlement.unsupported?null:
          settled==SmartBetAnalysisSettlement.correct);
      (f.market==market?same:others).add(result);
    }
    int order(GoalVdLineReviewedForecast a,GoalVdLineReviewedForecast b){
      final engine=a.engine.index.compareTo(b.engine.index);
      return engine!=0?engine:a.market.compareTo(b.market);
    }
    same.sort(order);others.sort(order);
    return GoalVdLineIntelligentReview(selectedStatus:selectedStatus,
      originalStatus:originalStatus,manual:pick.editedByUser,conflictingScore:conflict,
      preMatchSaved:savedBefore,savedProbability:savedP,savedSquaredError:error,
      sameMarket:List.unmodifiable(same),otherMarkets:List.unmodifiable(others));
  }
}
