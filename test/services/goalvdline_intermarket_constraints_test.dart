import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket_constraints.dart';
void main(){
 final now=DateTime.utc(2026,12,8,8);
 IntermarketQuoteGroup group(List<String> labels,List<double> p)=>IntermarketQuoteGroup(labels,p.map((x)=>1/x).toList());
 IntermarketSnapshot snap(Map<String,IntermarketQuoteGroup> groups,{Map<IntermarketMarket,IntermarketPair> pairs=const {}})=>
   IntermarketSnapshot(fixtureId:1,bookmakerId:8,bookmaker:'Demo',updatedAt:now,pairs:pairs,additional:groups);
 test('complete 1X2 derives double chance',(){
   final r=const GoalVdLineIntermarketConstraints().analyze(snap({'1X2':group(['1','X','2'],[.5,.3,.2])}));
   expect(r.unavailable,isNull);expect(r.ranges['1'],isNull);
   expect(r.ranges['1X']!.lower,closeTo(.8,1e-8));expect(r.ranges['1X']!.upper,closeTo(.8,1e-8));
 });
 test('nested inconsistent goal totals abstain',(){
   final r=const GoalVdLineIntermarketConstraints().analyze(snap({'O/U 2.5':group(['OVER 2.5','UNDER 2.5'],[.8,.2])},
     pairs:{IntermarketMarket.over15:const IntermarketPair(2,2)}));
   expect(r.unavailable,isNotNull);expect(r.ranges,isEmpty);
 });
 test('known score distribution satisfies all tested ranges',(){
   // 0:0 .1, 1:0 .2, 2:0 .2, 1:1 .1, 2:1 .2, 0:2 .2.
   final r=const GoalVdLineIntermarketConstraints().analyze(snap({
     '1X2':group(['1','X','2'],[.6,.2,.2]),
     'O/U 2.5':group(['OVER 2.5','UNDER 2.5'],[.2,.8]),
     'CASA O/U 1.5':group(['CASA OVER 1.5','CASA UNDER 1.5'],[.4,.6]),
   },pairs:{
     IntermarketMarket.bothScore:IntermarketPair(1/.3,1/.7),
     IntermarketMarket.over15:IntermarketPair(1/.7,1/.3),
     IntermarketMarket.homeScores:IntermarketPair(1/.7,1/.3),
     IntermarketMarket.awayScores:IntermarketPair(1/.5,1/.5),
   }));
   expect(r.unavailable,isNull);
   for(final item in {'0-0':.1,'2-0':.2,'Casa 2+ gol, ospite 0':.2,'1-1':.1}.entries){
     final range=r.ranges[item.key]!;
     expect(range.lower,lessThanOrEqualTo(item.value+1e-8));
     expect(range.upper,greaterThanOrEqualTo(item.value-1e-8));
   }
 });
 test('parser rejects partial groups and first half',(){
   Map<String,dynamic> bet(int id,List<String> names)=>{'id':id,'values':[for(final n in names){'value':n,'odd':id==1?'3.00':'2.00'}]};
   final r=parseIntermarketAdditional([bet(1,['Home','Draw','Away']),bet(5,['Over 2.5','Under 2.5']),
     bet(16,['Over 1.5','Under 1.5']),bet(6,['Over 3.5','Under 3.5']),bet(17,['Over 2.5'])]);
   expect(r.keys.toSet(),{'1X2','O/U 2.5','CASA O/U 1.5'});
 });
}
