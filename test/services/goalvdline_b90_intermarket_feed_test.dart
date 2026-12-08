import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
void main(){
 final now=DateTime.utc(2026,12,8,12);
 Map<String,dynamic> book(String name,{bool suspended=false})=>{'id':1,'name':name,'bets':[
   {'id':1,'values':[for(final n in ['Home','Draw','Away']){'value':n,'odd':'3.0','suspended':suspended}]},
   {'id':5,'values':[for(final n in ['Over 2.5','Under 2.5']){'value':n,'odd':'2.0','suspended':suspended}]},
 ]};
 Map<String,dynamic> row(String update,{int fixture=123,String name='Demo',bool suspended=false})=>
   {'fixture':{'id':fixture},'update':update,'bookmakers':[book(name,suspended:suspended)]};
 test('partial base coverage with complete additional groups is accepted and explicit offset supported',(){
   final d=IntermarketFeedDiagnostics();
   final r=const IntermarketFeedParser().parse(rows:[row('2026-12-08T11:30:00+0000')],
     fixtureId:123,now:now,allowsBookmaker:(_)=>true,diagnostics:d);
   expect(r.single.additional.length,2);
   expect(r.single.complete,isFalse);
   expect(d.accepted,1);
 });
 test('diagnostics distinguish identity, staleness, invalid timezone, filter and incomplete group',(){
   final d=IntermarketFeedDiagnostics();
   final r=const IntermarketFeedParser().parse(rows:[
     row('2026-12-08T11:00:00Z',fixture:999),
     row('2026-12-08T07:00:00Z'),
     row('2026-12-08T11:00:00'),
     row('2026-12-08T11:00:00Z',name:'Excluded'),
     row('2026-12-08T11:00:00Z',suspended:true),
   ],fixtureId:123,now:now,allowsBookmaker:(n)=>n!='Excluded',diagnostics:d);
   expect(r,isEmpty);expect(d.wrongIdentity,1);expect(d.stale,1);
   expect(d.missingTime,1);expect(d.filtered,1);expect(d.incomplete,1);
 });
}
