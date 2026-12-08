import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
void main(){
  final now=DateTime.utc(2026,12,8,8), kickoff=DateTime.utc(2026,12,8,18);
  IntermarketPair fair(double p)=>IntermarketPair(1/p,1/(1-p));
  IntermarketSnapshot snap({double b=.5,double o=.75,double h=.8,double a=.6})=>
    IntermarketSnapshot(fixtureId:1,bookmakerId:8,bookmaker:'Demo',updatedAt:now,
      pairs:{IntermarketMarket.bothScore:fair(b),IntermarketMarket.over15:fair(o),
        IntermarketMarket.homeScores:fair(h),IntermarketMarket.awayScores:fair(a)});
  test('sharp bounds, not manufactured exact score',(){
    final s=const GoalVdLineIntermarket().analyze(snap());
    expect(s.coherent,isTrue);
    expect(s.ranges['0-0']!.lower,closeTo(.1,1e-8));
    expect(s.ranges['Segna solo casa']!.lower,closeTo(.3,1e-8));
    expect(s.ranges['Almeno 2 gol, una sola squadra segna']!.lower,closeTo(.25,1e-8));
    expect(s.ranges['Casa 2+ gol, ospite 0']!.lower,closeTo(.15,1e-8));
    expect(s.ranges['Casa 2+ gol, ospite 0']!.upper,closeTo(.25,1e-8));
    expect(s.ranges['2-0 esatto']!.lower,0);
    expect(s.ranges['2-0 esatto']!.upper,closeTo(.25,1e-8));
    expect(snap().usable(fixture:1,kickoff:kickoff,now:now),isTrue);
    expect(snap().usable(fixture:1,kickoff:kickoff,now:now.add(const Duration(hours:4))),isFalse);
  });
  test('incompatible normalization abstains',(){
    final s=const GoalVdLineIntermarket().analyze(snap(b:.53,o:.83,h:.95,a:.83));
    expect(s.coherent,isFalse);expect(s.ranges,isEmpty);
  });
  Map<String,dynamic> bet(int id,String a,String b)=>{'id':id,'values':[
    {'value':a,'odd':'2.00'},{'value':b,'odd':'2.00'}]};
  Map<String,dynamic> book(int id,List<dynamic> bets)=>{'id':id,'name':'Demo $id','bets':bets};
  Map<String,dynamic> row(List<dynamic> books,{DateTime? at,int fixture=1})=>
    {'fixture':{'id':fixture},'update':(at??now).toIso8601String(),'bookmakers':books};
  test('no cross-book or cross-time mixing; full-time complete pairs',(){
    final bets=[bet(8,'Yes','No'),bet(5,'Over 1.5','Under 1.5'),
      bet(43,'Yes','No'),bet(17,'Over 0.5','Under 0.5')];
    const parser=IntermarketFeedParser();
    List<IntermarketSnapshot> parse(List<dynamic> rows)=>parser.parse(rows:rows,
      fixtureId:1,now:now,allowsBookmaker:(_)=>true);
    expect(parse([row([book(8,bets)])]).single.complete,isTrue);
    final split=parse([row([book(8,bets.take(2).toList()),book(9,bets.skip(2).toList())])]);
    expect(split.length,2);expect(split.every((s)=>!s.complete),isTrue);
    final times=parse([row([book(8,bets.take(2).toList())]),
      row([book(8,bets.skip(2).toList())],at:now.subtract(const Duration(minutes:10)))]);
    expect(times.length,2);expect(times.every((s)=>!s.complete),isTrue);
    expect(parse([row([book(8,bets)],fixture:2)]),isEmpty);
    expect(parse([row([book(8,bets)],at:now.subtract(const Duration(hours:4)))]),isEmpty);
    final missing=parse([row([book(8,[bet(8,'Yes','Other'),bet(6,'Over 1.5','Under 1.5'),bet(43,'Yes','No')])])]).single;
    expect(missing.pairs.length,1);expect(missing.complete,isFalse);
    expect(const GoalVdLineIntermarket().analyze(missing).ranges,isEmpty);
  });
}
