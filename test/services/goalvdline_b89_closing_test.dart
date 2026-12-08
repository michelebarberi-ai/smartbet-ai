import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/personal_coupon_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket_constraints.dart';
import 'package:smartbet_ai_new/services/smartbet_ai_service.dart';
void main(){
 test('explicit choice retains alternatives and requires resolution',(){
   PersonalSelection p(String m)=>PersonalSelection(fixtureId:'7',match:'Demo',market:m,source:'Demo',capturedAt:DateTime.utc(2026,12,8));
   final c=PersonalCoupon(id:'c',name:'Demo',selections:[p('1'),p('GOAL')]);
   expect(c.unresolvedChoices,isTrue);expect(c.activeSelections,isEmpty);
   final chosen=PersonalCoupon.fromJson(c.copyWith(preferredMarkets:{'7':'GOAL'}).toJson());
   expect(chosen.unresolvedChoices,isFalse);expect(chosen.activeSelections.single.market,'GOAL');
   expect(chosen.selections.length,2);
 });
 test('diagnostics distinguish quota and temporary request limits',(){
   expect(SmartBetAiService.backendDiagnostic(503,'ai_billing_unavailable',''),contains('fatturazione'));
   expect(SmartBetAiService.backendDiagnostic(429,'',''),contains('limite temporaneo'));
   expect(SmartBetAiService.backendDiagnostic(401,'','secret'),isNot(contains('secret')));
 });
 test('complete European handicap group; no Asian input',(){
   Map<String,dynamic> bet(int id)=>{'id':id,'values':[for(final n in ['Home -1','Draw -1','Away -1']){'value':n,'odd':'3.0'}]};
   final groups=parseIntermarketAdditional([bet(9),bet(4)]);
   expect(groups.keys,contains('HCP EURO CASA -1'));
   expect(groups.length,1);
   final snap=IntermarketSnapshot(fixtureId:1,bookmakerId:2,bookmaker:'Demo',updatedAt:DateTime.utc(2026,12,8),pairs:{},additional:groups);
   final study=const GoalVdLineIntermarketConstraints().analyze(snap);
   expect(study.unavailable,isNull);
   expect(study.ranges['1']!.lower,greaterThanOrEqualTo(2/3-1e-8));
 });
}
