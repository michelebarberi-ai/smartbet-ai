import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_cached_input.dart';

void main(){
  final now=DateTime.utc(2026,12,6,16);
  MatchModel fixture({String status='NS',String date='2026-12-06T20:00:00Z'})=>MatchModel(
    fixtureId:9,homeTeamId:1,awayTeamId:2,homeTeam:'Casa',awayTeam:'Ospite',
    league:'Serie A',leagueId:135,country:'Italy',countryCode:'IT',
    date:date,statusShort:status,leagueType:'domestic',isEuropeanCup:false,
    isFriendly:false,isNational:false,aiWeight:.8,smartScore:0,homeWin:0,draw:0,
    awayWin:0,valueBet:'',odd:0);
  BookmakerOdds market({int id=9,int bookId=6,DateTime? time,double home=1.8})=>
    BookmakerOdds(fixtureId:id,bookmakerId:bookId,bookmakerName:'Test book',
      homeOdd:home,drawOdd:3.5,awayOdd:4.5,updatedAt:time);
  test('complete recent single-book tuple keeps identity and original values',(){
    final q=GoalVdLineQuoteLabCachedInput.fromMarket(match:fixture(),now:now,
      market:market(time:now.subtract(const Duration(minutes:10))));
    expect(q,isNotNull);
    expect(q!.bookmaker,'Test book #6');
    expect(q.odds.values,[1.8,3.5,4.5]);
    expect(q.updatedAt,now.subtract(const Duration(minutes:10)));
  });
  test('reject stale, future, incomplete, unidentifiable, or live snapshot',(){
    GoalVdLineQuoteLabCachedInput? read(BookmakerOdds? m,{MatchModel? match})=>
      GoalVdLineQuoteLabCachedInput.fromMarket(match:match??fixture(),market:m,now:now);
    expect(read(null),isNull);
    expect(read(market()),isNull);
    expect(read(market(time:now.subtract(const Duration(minutes:30)))),isNull);
    expect(read(market(time:now.add(const Duration(seconds:1)))),isNull);
    expect(read(market(id:10,time:now)),isNull);
    expect(read(market(bookId:0,time:now)),isNull);
    expect(read(market(home:1,time:now)),isNull);
    expect(read(market(time:now),match:fixture(status:'1H')),isNull);
    expect(read(market(time:now),match:fixture(date:'2026-12-06T15:00:00Z')),isNull);
  });
}
