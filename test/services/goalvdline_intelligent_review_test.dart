import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_intelligent_review_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_native_forecast_study.dart';
import 'package:smartbet_ai_new/services/personal_coupon_store.dart';
import 'package:smartbet_ai_new/services/personal_coupon_review_service.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';

void main(){
  final kickoff=DateTime.utc(2026,12,5,20);
  final saved=kickoff.subtract(const Duration(hours:2));
  final known=kickoff.add(const Duration(hours:3));
  final now=known.add(const Duration(hours:1));
  final pick=PersonalSelection(fixtureId:'7',match:'Casa - Ospite',
    country:'Italia',league:'Serie A',market:'1',source:'Analisi',
    capturedAt:saved,kickoffAt:kickoff,probability:80,
    verifiedHomeGoals:0,verifiedAwayGoals:1,scoreVerifiedAt:known);
  GoalVdLineNativeForecast f(String market,{DateTime? at,
    SmartBetAnalysisEngine engine=SmartBetAnalysisEngine.smartBet})=>
    GoalVdLineNativeForecast(engine:engine,fixtureId:7,country:'Italia',
      league:'Serie A',market:market,provenance:'test',
      kickoff:kickoff,recordedAt:at??saved.subtract(const Duration(minutes:1)),
      probability:.75);
  const svc=GoalVdLineIntelligentReviewService();
  test('original and manual choice are evaluated separately',(){
    final r=svc.review(pick:pick.withChosenMarket('X2'),
      forecasts:[f('1'),f('X2'),f('1'),f('2',at:saved.add(const Duration(minutes:1)))],
      history:[],asOf:now);
    expect(r.manual,isTrue);
    expect(r.originalStatus,PersonalPickReviewStatus.wrong);
    expect(r.selectedStatus,PersonalPickReviewStatus.correct);
    expect(r.savedSquaredError,closeTo(.64,1e-8));
    expect(r.sameMarket,hasLength(1));
    expect(r.sameMarket.single.hit,isFalse);
    expect(r.otherMarkets,hasLength(1));
    expect(r.otherMarkets.single.hit,isTrue);
  });
  test('no future outcome or post-save forecast is used',(){
    final r=svc.review(pick:pick,forecasts:[f('1'),
      f('X',at:saved.add(const Duration(minutes:1)))],history:[],
      asOf:saved.add(const Duration(minutes:2)));
    expect(r.originalStatus,PersonalPickReviewStatus.pending);
    expect(r.savedSquaredError,isNull);
    expect(r.sameMarket.single.hit,isNull);
    expect(r.otherMarkets,isEmpty);
  });
  test('conflicting verified outcome suspends attribution',(){
    final record=SmartBetAnalysisRecord(engine:SmartBetAnalysisEngine.smartBet,
      fixtureId:7,homeTeam:'Casa',awayTeam:'Ospite',league:'Serie A',country:'Italia',
      matchDate:kickoff,market:'1',probability:.8,smartScore:80,
      confidence:null,classification:null,qualified:null,sources:[],
      prospectiveEligible:true,status:SmartBetAnalysisStatus.correct,
      actualHomeGoals:2,actualAwayGoals:0,firstSeenAt:saved,lastSeenAt:saved,
      resolvedAt:known);
    final r=svc.review(pick:pick,forecasts:[f('1')],history:[record],asOf:now);
    expect(const PersonalCouponReviewService().review(pick,[record]).status,
      PersonalPickReviewStatus.disputed);
    expect(r.conflictingScore,isTrue);
    expect(r.originalStatus,PersonalPickReviewStatus.disputed);
    expect(r.sameMarket,isEmpty);
    expect(r.savedSquaredError,isNull);
  });
}
