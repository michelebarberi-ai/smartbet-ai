import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_policy.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/services/goalvdline_quote_lab_cached_input.dart';
import 'package:smartbet_ai_new/services/smartbet_sports_market_selector.dart';

Map<String, Object> fixture(String bookmaker, int id, String homeOdd) => {
  'bookmakers': [
    {
      'id': id, 'name': bookmaker,
      'bets': [
        {'id': 1, 'name': 'Match Winner', 'values': [
          {'value': 'Home', 'odd': homeOdd},
          {'value': 'Draw', 'odd': '3.10'},
          {'value': 'Away', 'odd': '4.00'},
        ]},
      ],
    },
  ],
};

void main() {
  setUp(OddsService.clearCache);

  test('B87: real parser exposes dated single-book terna to Quote Lab', () async {
    final now=DateTime.utc(2026,12,7,9,25);
    final stale=now.subtract(const Duration(hours:5));
    final recent=now.subtract(const Duration(hours:2));
    final service=OddsService(now:()=>now,client:MockClient((_) async =>
      http.Response(jsonEncode({
        'errors': <String,Object>{},
        'response': [
          {...fixture('Bet365',5,'2.10'),'update':stale.toIso8601String()},
          {...fixture('Sisal',8,'1.80'),'update':recent.toIso8601String()},
        ],
      }),200)));
    final match=MatchModel(fixtureId:920087,homeTeamId:1,awayTeamId:2,
      homeTeam:'Casa',awayTeam:'Ospite',league:'Serie A',leagueId:135,
      country:'Italy',countryCode:'IT',date:'2026-12-07T20:00:00Z',
      statusShort:'NS',leagueType:'domestic',isEuropeanCup:false,
      isFriendly:false,isNational:false,aiWeight:0.8,smartScore:0,
      homeWin:0,draw:0,awayWin:0,valueBet:'',odd:0);
    final feed=await service.getFixtureMarketOdds(fixtureId:match.fixtureId,
      italianBookmakerOnly:true);
    expect(feed?.matchWinner?.referenceMarket.bookmakerName,'Bet365');
    expect(feed?.matchWinner?.singleBookMarkets,hasLength(2));
    final research=GoalVdLineQuoteLabCachedInput.fromResearchMarket(
      match:match,market:feed?.matchWinner,now:now);
    expect(research?.bookmaker,'Sisal #8');
    expect(research?.updatedAt,recent);
    expect(research?.odds.values,[1.80,3.10,4.00]);
    service.dispose();
  });

  test('B47: when Sisal is missing, read actual quote from another bookmaker',
      () async {
    final service = OddsService(client: MockClient((_) async =>
        http.Response(jsonEncode({
          'errors': <String, Object>{},
          'response': [fixture('Bet365', 5, '1.26')],
        }), 200)));
    final odds = await service.getFixtureMarketOdds(fixtureId: 920001);
    expect(odds?.oddFor('1')?.odd, 1.26);
    expect(odds?.oddFor('1')?.bookmakerName, 'Bet365');
    expect(GoalVdLineQuotePolicy.isPlayable(odds?.oddFor('1')?.odd), true);
    service.dispose();
  });

  test('B65: filtro Italia esclude quote estere e usa quota locale reale',
      () async {
    var calls = 0;
    final service = OddsService(client: MockClient((_) async {
      calls++;
      return http.Response(jsonEncode({
        'errors': <String, Object>{},
        'response': [
          fixture('Pinnacle', 12, '2.10'),
          fixture('Sisal', 8, '1.44'),
        ],
      }), 200);
    }));
    const fixtureId = 920065;
    final global = await service.getFixtureMarketOdds(fixtureId: fixtureId);
    expect(global?.oddFor('1')?.odd, 2.10);
    final italian = await service.getFixtureMarketOdds(
      fixtureId: fixtureId,
      italianBookmakerOnly: true,
    );
    expect(italian?.oddFor('1')?.odd, 1.44);
    expect(italian?.oddFor('1')?.bookmakerName, 'Sisal');
    expect(italian?.bookmakerCount, 1);
    // La cache della ricerca globale non deve contaminare la ricerca IT.
    expect(calls, 2);
    service.dispose();
  });

  test('B65: quota solo estera non puo essere attribuita all Italia',
      () async {
    final service = OddsService(client: MockClient((_) async =>
        http.Response(jsonEncode({
          'errors': <String, Object>{},
          'response': [fixture('Pinnacle', 12, '1.85')],
        }), 200)));
    final italian = await service.getFixtureMarketOdds(
      fixtureId: 920066, italianBookmakerOnly: true,
    );
    expect(italian?.oddFor('1'), isNull);
    expect(italian?.bookmakerCount, 0);
    service.dispose();
  });

  test('B47: no bookmaker quote never becomes an invented playable pick',
      () async {
    final service = OddsService(client: MockClient((_) async =>
        http.Response(jsonEncode({
          'errors': <String, Object>{},
          'response': <Object>[],
        }), 200)));
    final odds = await service.getFixtureMarketOdds(fixtureId: 920002);
    final recommendation = SmartBetSportsMarketSelector.recommend(
      sportsProbabilities: const {'UNDER 4.5': 94, 'OVER 1.5': 82},
      quotedOdds: {
        if (odds?.oddFor('UNDER 4.5') != null)
          'UNDER 4.5': odds!.oddFor('UNDER 4.5')!.odd,
      },
      minimumProbability: 65,
    )!;
    expect(recommendation.primary.market, 'UNDER 4.5');
    expect(recommendation.couponPick, isNull);
    service.dispose();
  });

  test('B47: 1.20 quote cannot displace more likely sporting outcome',
      () {
    final rec = SmartBetSportsMarketSelector.recommend(
      sportsProbabilities: const {
        'UNDER 4.5': 94, 'OVER 1.5': 82, 'GOAL': 70,
      },
      quotedOdds: const {
        'UNDER 4.5': 1.10, 'OVER 1.5': 1.20, 'GOAL': 1.24,
      },
      minimumProbability: 65,
    )!;
    expect(rec.primary.market, 'UNDER 4.5');
    expect(rec.primaryOdd, 1.10);
    expect(rec.couponPick?.market, 'GOAL');
    expect(rec.couponPick?.odd, 1.24);
  });
}
