import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/personal_coupon_store.dart';
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 test('research is not a selection, deduplicates, validates freshness, survives JSON',()async{
  SharedPreferences.setMockInitialValues({});
  final store=PersonalCouponStore.instance;
  await store.create('Studio');
  final id=store.coupons.last.id;
  final now=DateTime.utc(2026,12,8,12),kickoff=DateTime.utc(2026,12,8,18);
  PersonalResearchObservation row(String method,{double low=.2,double high=.4})=>PersonalResearchObservation(
    fixtureId:'23',match:'Casa – Ospite',market:'1',method:method,bookmaker:'Demo',
    country:'Italia',league:'Demo',kickoffAt:kickoff,quotedAt:now,lower:low,upper:high,
    samples:method=='Historical'?120:null,days:method=='Historical'?40:null);
  final a=row('Historical',low:.4,high:.4),b=row('Intermarket');
  expect(await store.addResearch(id,[a,b],authorized:false,now:now),0);
  expect(await store.addResearch(id,[a,b],authorized:true,now:now),2);
  expect(await store.addResearch(id,[a,b],authorized:true,now:now),0);
  expect(await store.addResearch(id,[a],authorized:true,now:kickoff),0);
  final restored=PersonalCoupon.fromJson(store.coupons.last.toJson());
  expect(restored.selections,isEmpty);expect(restored.allFixtureIds,{'23'});
  expect(restored.research.length,2);expect(restored.research.last.upper,.4);
  await store.removeResearch(id,a.key);
  expect(store.coupons.last.research.single.method,'Intermarket');
  await store.delete(id);
 });
}
