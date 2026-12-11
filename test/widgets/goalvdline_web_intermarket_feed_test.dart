import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/web_preview/synthetic_intermarket_feed.dart';
import 'package:smartbet_ai_new/web_preview/native_quote_diagnostic.dart';
import 'package:smartbet_ai_new/web_preview/native_research/goalvdline_intermarket.dart';

void main(){
  final now=DateTime.utc(2025,1,1,11),kickoff=DateTime.utc(2025,1,1,15);
  IntermarketSnapshot read(List<dynamic> rows,{DateTime? at})=>
    parseSyntheticIntermarketSnapshot(rows:rows,fixtureId:900000001,
      bookmakerId:900000001,bookmaker:'Fonte demo',kickoff:kickoff,now:at??now);
  List<dynamic> bets(Map<String,dynamic> row)=>row['bookmakers'][0]['bets'] as List<dynamic>;
  test('W31B original feed parser supplies coherent full-time pairs',(){
    final snapshot=read([syntheticIntermarketFeedRow()]);
    expect(snapshot.complete,isTrue);
    expect(snapshot.pairs.length,4);
    expect(snapshot.pairs[IntermarketMarket.bothScore]!.normalized,closeTo(.4,1e-10));
    expect(runIntermarketDiagnostic().base.coherent,isTrue);
    expect(runIntermarketDiagnostic(incompatible:true).base.coherent,isFalse);
  });
  test('W31B rejects wrong identity, stale, future, local timestamp and kickoff',(){
    for(final stamp in ['2025-01-01T07:00:00Z','2025-01-01T12:00:00Z','2025-01-01T10:00:00']){
      expect(()=>read([syntheticIntermarketFeedRow()..['update']=stamp]),throwsFormatException);
    }
    expect(()=>read([syntheticIntermarketFeedRow()..['fixture']={'id':900000002}]),throwsFormatException);
    final wrong=syntheticIntermarketFeedRow();
    wrong['bookmakers'][0]['id']=900000002;
    expect(()=>read([wrong]),throwsFormatException);
    expect(()=>read([syntheticIntermarketFeedRow()],at:kickoff),throwsFormatException);
  });
  test('W31B refuses incomplete and conflicting quotes, never joins times or books',(){
    final a=syntheticIntermarketFeedRow(),b=syntheticIntermarketFeedRow();
    bets(a).removeLast();bets(b).removeAt(0);
    b['update']='2025-01-01T10:01:00Z';
    expect(()=>read([a,b]),throwsFormatException);
    final split=syntheticIntermarketFeedRow();
    final list=bets(split),last=list.removeLast();
    (split['bookmakers'] as List).add({'id':900000002,'name':'Fonte demo','bets':[last]});
    expect(()=>read([split]),throwsFormatException);
    final conflict=syntheticIntermarketFeedRow();
    (bets(conflict)[0]['values'] as List).add({'value':'Yes','odd':'3.0'});
    expect(()=>read([conflict]),throwsFormatException);
    final suspended=syntheticIntermarketFeedRow();
    bets(suspended)[0]['values'][0]['suspended']=true;
    expect(()=>read([suspended]),throwsFormatException);
    expect(()=>read([syntheticIntermarketFeedRow(),syntheticIntermarketFeedRow(incompatible:true)]),throwsFormatException);
  });
}
