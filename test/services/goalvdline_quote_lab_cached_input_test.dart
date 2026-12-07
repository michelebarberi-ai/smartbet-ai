import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_local_archive.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_cached_input.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(()=>SharedPreferences.setMockInitialValues({}));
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
  test('local archive is opt-in, immutable and matches only verified FT outcomes',()async{
    final archive=GoalVdLineQuoteLabLocalArchive();
    final first=GoalVdLineQuoteLabCachedInput.fromMarket(match:fixture(),now:now,
      market:market(time:now.subtract(const Duration(minutes:10))))!;
    final second=GoalVdLineQuoteLabCachedInput.fromMarket(match:fixture(),now:now,
      market:market(time:now,home:1.9))!;
    expect(await archive.capture([first],at:now),0);
    expect(await archive.read(),isEmpty);
    await archive.setEnabled(true);
    expect(await archive.capture([first],at:now),1);
    expect(await archive.capture([second],at:now),0);
    expect(await archive.capture([first],at:first.kickoff),0);
    final rows=await archive.read();
    expect(rows.single.odds.home,1.8);
    final known=first.kickoff.add(const Duration(hours:4));
    SmartBetAnalysisRecord record(int h,int a)=>SmartBetAnalysisRecord(
      engine:SmartBetAnalysisEngine.smartBet,fixtureId:9,homeTeam:'Casa',awayTeam:'Ospite',
      league:'Serie A',country:'Italy',matchDate:first.kickoff,market:'1',probability:.6,
      smartScore:80,confidence:null,classification:null,qualified:null,sources:[],
      prospectiveEligible:true,status:h>a?SmartBetAnalysisStatus.correct:SmartBetAnalysisStatus.wrong,
      actualHomeGoals:h,actualAwayGoals:a,firstSeenAt:now,lastSeenAt:now,resolvedAt:known);
    expect(archive.samples(rows,[record(1,1)],asOf:known),isEmpty);
    final after=known.add(const Duration(seconds:1));
    expect(archive.samples(rows,[record(1,1)],asOf:after).single.outcome,1);
    expect(archive.samples(rows,[record(1,1),record(2,1)],asOf:after),isEmpty);
    await archive.setEnabled(false);
    expect(await archive.enabled(),isFalse);
    expect(await archive.capture([first],at:now),0);
    expect(await archive.read(),hasLength(1));
  });
  test('complete recent single-book tuple keeps identity and original values',(){
    final q=GoalVdLineQuoteLabCachedInput.fromMarket(match:fixture(),now:now,
      market:market(time:now.subtract(const Duration(minutes:10))));
    expect(q,isNotNull);
    expect(q!.bookmaker,'Test book #6');
    expect(q.odds.values,[1.8,3.5,4.5]);
    expect(q.updatedAt,now.subtract(const Duration(minutes:10)));
  });
  test('B87 research accepts provider cadence, without weakening collection', () {
    final twoHours = now.subtract(const Duration(hours:2));
    final book = market(time:twoHours);
    const best = BestOdd(outcome:'1',odd:1.8,bookmakerId:6,bookmakerName:'Test book');
    MatchOdds tuple(BookmakerOdds b, {List<BookmakerOdds> others = const []}) =>
      MatchOdds(fixtureId:9,referenceMarket:b,bestHome:best,bestDraw:best,
        bestAway:best,bookmakerCount:1,singleBookMarkets:others);
    expect(GoalVdLineQuoteLabCachedInput.fromMarket(match:fixture(),market:book,now:now),isNull);
    final input = GoalVdLineQuoteLabCachedInput.fromResearchMarket(match:fixture(),
      market:tuple(market(time:now.subtract(const Duration(hours:5))),others:[book]),now:now);
    expect(input?.updatedAt,twoHours);
    expect(input?.odds.values,[1.8,3.5,4.5]);
    expect(GoalVdLineQuoteLabCachedInput.fromResearchMarket(match:fixture(),
      market:tuple(market(time:now.subtract(const Duration(hours:4)))),now:now),isNull);
    expect(GoalVdLineQuoteLabCachedInput.fromResearchMarket(match:fixture(),
      market:tuple(market(time:now.add(const Duration(seconds:1)))),now:now),isNull);
    expect(GoalVdLineQuoteLabCachedInput.fromResearchMarket(match:fixture(status:'1H'),
      market:tuple(book),now:now),isNull);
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
