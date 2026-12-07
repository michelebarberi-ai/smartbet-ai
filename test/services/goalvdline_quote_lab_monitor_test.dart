import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_cached_input.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_monitor.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  final at=DateTime.utc(2026,12,7,12);
  final kickoff=at.add(const Duration(hours:2));
  GoalVdLineQuoteLabCachedInput input(int id){
    final match=MatchModel(fixtureId:id,homeTeamId:1,awayTeamId:2,
      homeTeam:'Casa',awayTeam:'Ospite',league:'Serie A',leagueId:135,
      country:'Italy',countryCode:'IT',date:kickoff.toIso8601String(),statusShort:'NS',
      leagueType:'domestic',isEuropeanCup:false,isFriendly:false,isNational:false,
      aiWeight:.8,smartScore:0,homeWin:0,draw:0,awayWin:0,valueBet:'',odd:0);
    return GoalVdLineQuoteLabCachedInput.fromMarket(match:match,now:at,
      market:BookmakerOdds(fixtureId:id,bookmakerId:8,bookmakerName:'Test',
        homeOdd:2,drawOdd:3.2,awayOdd:4,updatedAt:at.subtract(const Duration(hours:2))),
      maxAge:GoalVdLineQuoteLabCachedInput.researchMaxAge)!;
  }
  QuoteLabEstimate estimate(GoalVdLineQuoteLabCachedInput i,{bool enough=true}){
    final b=i.odds.baseline;
    if(!enough)return QuoteLabEstimate(b,null,null,79,30);
    final f=[.30,.20,.50];
    return QuoteLabEstimate(b,f,[for(var j=0;j<3;j++)(f[j]*150+50*b[j])/200],150,40);
  }
  Map<String,dynamic> score(int id,{String status='FT',int h=0,int a=1,DateTime? date})=> {
    'fixture':{'id':id,'date':(date??kickoff).toIso8601String(),'status':{'short':status}},
    'score':{'fulltime':{'home':h,'away':a}},'goals':{'home':9,'away':9}};
  test('consent, immutable first pre-match observation, coverage and paired metrics',()async{
    final monitor=GoalVdLineQuoteLabMonitor();
    final i=input(1), j=input(2);
    final es={1:estimate(i),2:estimate(j,enough:false)};
    expect(await monitor.capture([i,j],es,at:at),0);
    await monitor.setEnabled(true);
    expect(await monitor.capture([i,j],es,at:at),2);
    expect(await monitor.capture([i],{1:estimate(i,enough:false)},at:at),0);
    expect(await monitor.capture([input(3)],{3:estimate(input(3))},at:kickoff),0);
    expect(await monitor.settle([score(1)],at:kickoff.add(const Duration(hours:3))),0);
    final finished=kickoff.add(const Duration(hours:4));
    expect(await monitor.settle([score(1,status:'AWD'),score(2,date:kickoff.add(const Duration(minutes:1)))],at:finished),0);
    expect(await monitor.settle([score(1),score(1,h:2)],at:finished),0);
    expect(await monitor.settle([score(1,status:'PEN'),score(2)],at:finished),2);
    expect(await monitor.settle([score(1,h:2)],at:finished),0);
    final rows=await GoalVdLineQuoteLabMonitor().read();
    expect(rows.first.outcome,2);
    final s=QuoteLabMonitorStats.evaluate(rows);
    expect(s.registered,2);expect(s.resolved,2);expect(s.compared,1);
    expect(s.marketHits,0);expect(s.candidateHits,1);
    expect(s.different,1);expect(s.differentCandidateHits,1);
    expect(s.candidateBrier!,lessThan(s.marketBrier!));
    expect(s.minimumEvidence,isFalse);
    await monitor.setEnabled(false);
    expect(await monitor.capture([input(4)],{4:estimate(input(4))},at:at),0);
  });
}
