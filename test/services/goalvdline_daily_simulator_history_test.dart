import 'package:flutter_test/flutter_test.dart';
import '../../lib/models/match_model.dart';
import '../../lib/services/goalvdline_b92_fixture_evidence.dart';
import '../../lib/services/goalvdline_daily_simulator_history.dart';

final now = DateTime.utc(2026, 12, 16, 8);
MatchModel fixture(int id, {int? season = 2026, int league = 1}) =>
  MatchModel.fromApi({
    'fixture': {'id': id, 'date': now.add(const Duration(hours: 8)).toIso8601String(),
      'status': {'short': 'NS'}},
    'league': {'id': league, 'name': 'League', 'country': 'Italy', 'season': season},
    'teams': {'home': {'id': 1, 'name': 'Home'}, 'away': {'id': 2, 'name': 'Away'}},
  });

Map<String,dynamic> finished(int id, {int league = 1, bool shots = false,
    int season = 2026, int home = 1, int away = 2}) => {
  'fixture': {'id': id, 'date': now.subtract(Duration(days: id % 28 + 2))
    .toIso8601String(), 'status': {'short': 'FT'}},
  'league': {'id': league, 'season': season},
  'teams': {'home': {'id': home}, 'away': {'id': away}},
  'goals': {'home': 1, 'away': 1},
  if (shots) 'statistics': [
    for (final id in [home,away]) {'team': {'id': id},
      'statistics': [{'type': 'Shots on Goal', 'value': 5}]},
  ],
};

DateTime Function() clock() {
  var tick = 0;
  return () => now.add(Duration(milliseconds: tick++));
}

void main() {
  test('hydrates bounded batches with genuine matching shots; then reuses cache', () async {
    final cache = B92FixtureEvidenceCache();
    final requests = <List<int>>[];
    final service = DailySimulatorHistory(cache: cache, clock: clock(),
      coolingDown: () => false,
      loadSeason: (league,season) async {
        expect(league, 1); expect(season, 2026);
        return [for (var i=100;i<160;i++) finished(i),
          finished(999,season:2025)];
      },
      loadDetails: (ids) async {
        requests.add(ids);
        return [
          for (final id in ids) finished(id,shots:true),
          finished(9999,shots:true),
        ];
      });
    final fixtures = [for (var i=1;i<=5;i++) fixture(i)];
    final first = await service.collect(fixtures);
    expect(first.candidates.length, 5);
    expect(first.seasonRequests, 1);
    expect(first.detailRequests, 2);
    expect(requests.every((b) => b.length <= 20), isTrue);
    expect(cache.shotHistory(1,first.asOf).length, 40);
    expect(cache.shotHistory(1,first.asOf).any((r) =>
      r.fixtureId == 9999 || r.fixtureId == 999), isFalse);
    final second = await service.collect(fixtures);
    expect(second.candidates.length, 5);
    expect(second.seasonRequests + second.detailRequests, 0);
  });

  test('no season guess, no fake shots, and no mismatched details', () async {
    final cache = B92FixtureEvidenceCache();
    final service = DailySimulatorHistory(cache: cache, clock: clock(),
      coolingDown: () => false,
      loadSeason: (league,season) async => [
        for(var i=100;i<130;i++) finished(i),
      ],
      loadDetails: (ids) async => [
        for (final id in ids) finished(id,shots:true,away:77),
      ]);
    final none = await service.collect([fixture(1,season:null)]);
    expect(none.seasonRequests, 0);
    expect(none.candidates, isEmpty);
    final mismatch = await service.collect([fixture(2)]);
    expect(mismatch.candidates.length, 1);
    expect(mismatch.candidates.single.goalsOnly, isTrue);
    expect(cache.shotHistory(1,mismatch.asOf), isEmpty);
    expect(cache.scoreHistory(1,mismatch.asOf), isEmpty); // independent score cache
  });

  test('previous provider season and verified score-only fallback retain evidence', () async {
    final cache = B92FixtureEvidenceCache();
    final seasons = <int>[];
    final service = DailySimulatorHistory(cache:cache, clock:clock(),coolingDown:()=>false,
      loadSeason:(league,season) async {
        seasons.add(season);
        return [for(var i=0;i<(season==2026?8:25);i++) finished(season*100+i,season:season)];
      }, loadDetails:(_) async => []);
    final result=await service.collect([for(var i=1;i<=5;i++) fixture(i)]);
    expect(seasons,[2026,2025]);
    expect(result.candidates.length,5);
    expect(result.candidates.every((c)=>c.goalsOnly),isTrue);
    expect(result.candidates.first.competitionMatches,33);
    expect(cache.shotHistory(1,result.asOf),isEmpty);
  });
  test('global request cap, errors, pause and cache-only path are explicit', () async {
    var paused = false;
    final cache = B92FixtureEvidenceCache();
    final service = DailySimulatorHistory(cache:cache, clock:clock(),
      coolingDown: () => paused,
      loadSeason: (league,season) async => throw StateError('offline'),
      loadDetails: (_) async => throw StateError('must not fetch'));
    final fixtures = [for(var i=1;i<=20;i++) fixture(i,league:i)];
    final local = await service.collect(fixtures,enrich:false);
    expect(local.seasonRequests, 0);
    final capped = await service.collect(fixtures);
    expect(capped.seasonRequests, DailySimulatorHistory.maxSeasonRequests);
    expect(capped.failedRequests, capped.seasonRequests);
    expect(capped.detailRequests, 0);
    paused = true;
    final blocked = await service.collect(fixtures);
    expect(blocked.providerPaused,isTrue);
    expect(blocked.seasonRequests,0);
  });
}
