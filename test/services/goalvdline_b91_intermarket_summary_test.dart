import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket_summary.dart';
void main(){
 final time=DateTime.utc(2026,12,8,20,17);
 IntermarketSnapshot book(int id,String name,{required Map<IntermarketMarket,IntermarketPair> pairs,
   required Map<String,IntermarketQuoteGroup> additional})=>IntermarketSnapshot(
     fixtureId:77,bookmakerId:id,bookmaker:name,updatedAt:time,pairs:pairs,additional:additional);
 final betano=book(32,'Betano',pairs:{
   IntermarketMarket.bothScore:const IntermarketPair(1.98,1.70),
   IntermarketMarket.over15:const IntermarketPair(1.47,2.45),
   IntermarketMarket.awayScores:const IntermarketPair(1.45,2.55),
 },additional:{
   '1X2':IntermarketQuoteGroup(['1','X','2'],[2.47,2.95,2.90]),
   'O/U 2.5':IntermarketQuoteGroup(['OVER 2.5','UNDER 2.5'],[2.35,1.50]),
   'O/U 0.5':IntermarketQuoteGroup(['OVER 0.5','UNDER 0.5'],[1.10,5.50]),
   'O/U 3.5':IntermarketQuoteGroup(['OVER 3.5','UNDER 3.5'],[4.10,1.18]),
   'O/U 4.5':IntermarketQuoteGroup(['OVER 4.5','UNDER 4.5'],[6.90,1.06]),
 });
 const service=GoalVdLineIntermarketSummary();
 test('device example separates direct quote, single-group identity, true cross deduction',(){
   final s=service.analyze(betano,consistent:true,ranges:const {});
   expect(s.direct['OVER 1.5'],closeTo(.625,1e-8));
   expect(s.cross.firstWhere((f)=>f.market=='Almeno 2 gol, una sola squadra segna').range.lower,closeTo(.163043478,1e-8));
   expect(s.cross.firstWhere((f)=>f.market=='MULTIGOL 1-3').range.lower,closeTo(.6098484848,.001));
   expect(s.identities.containsKey('1X'),isTrue);
   expect(s.cross.any((f)=>f.market=='1X'),isFalse);
   expect(s.cross.any((f)=>f.market=='Segna solo casa'),isFalse);
 });
 test('Betfair equivalent markets disagree, never rescue inconsistent deduction',(){
   final b=book(3,'Betfair',pairs:{
     IntermarketMarket.bothScore:const IntermarketPair(1.95,1.80),
     IntermarketMarket.over15:const IntermarketPair(1.47,2.63),
   },additional:{
     '1X2':IntermarketQuoteGroup(['1','X','2'],[2.40,2.88,3.00]),
     'HCP EURO CASA -1':IntermarketQuoteGroup(['HCP EURO CASA -1 1','HCP EURO CASA -1 X','HCP EURO CASA -1 2'],[5.50,3.75,1.44]),
   });
   final s=service.analyze(b,consistent:false,ranges:const {});
   expect(s.cross,isEmpty);
   expect(s.divergences.single.event,'Vittoria casa');
   expect(s.divergences.single.gap,closeTo(.013,.002));
   expect(s.direct,isNotEmpty);
 });
 test('duplicate source is not independent; comparison never averages',(){
   final s=service.analyze(betano,consistent:true,ranges:const {});
   final one=IntermarketSourceSummary(betano,s,true);
   expect(service.compareSources([one,one],cross:true),isEmpty);
   final other=book(8,'Other',pairs:{
     IntermarketMarket.bothScore:const IntermarketPair(2,2),
     IntermarketMarket.over15:const IntermarketPair(1.25,5),
   },additional:{});
   final two=IntermarketSourceSummary(other,service.analyze(other,consistent:true,ranges:const {}),true);
   final result=service.compareSources([one,two],cross:true).single;
   expect(result.lower,closeTo(.163043478,1e-8));expect(result.upper,closeTo(.3,1e-8));
   expect(result.sources.length,2);
 });
}
