import 'package:flutter_test/flutter_test.dart';
import '../../lib/models/match_model.dart';
import '../../lib/services/goalvdline_b92_fixture_evidence.dart';
import '../../lib/services/goalvdline_daily_simulator_history.dart';
import '../../lib/services/goalvdline_daily_simulator_run.dart';

final cutoff = DateTime.utc(2026,12,16,10);

MatchModel fixture(int id) => MatchModel.fromApi({
  'fixture': {'id': id, 'date': cutoff.add(const Duration(hours: 4)).toIso8601String(),
    'status': {'short': 'NS'}},
  'league': {'id': 1, 'name': 'Domestic League', 'country': 'Italy', 'season': 2026},
  'teams': {'home': {'id': id * 2 - 1, 'name': 'Home $id'},
    'away': {'id': id * 2, 'name': 'Away $id'}},
});

Map<String,dynamic> observation(int id, int team) => {
  'fixture': {'id': id, 'date': cutoff.subtract(const Duration(days: 3)).toIso8601String(),
    'status': {'short':'FT'}},
  'league': {'id':1,'season':2026},
  'teams': {'home':{'id':team},'away':{'id':99}},
  'goals': {'home':2,'away':1},
  'statistics': [
    {'team':{'id':team},'statistics':[{'type':'Shots on Goal','value':6}]},
    {'team':{'id':99},'statistics':[{'type':'Shots on Goal','value':4}]},
  ],
};

DailySimulatorHistory history(DateTime Function() clock) {
  final cache = B92FixtureEvidenceCache();
  cache.ingest([
    for (var team=1;team<=12;team++)
      for (var i=0;i<team+4;i++) observation(1000+team*100+i,team),
  ],observedAt:cutoff.subtract(const Duration(days:1)));
  return DailySimulatorHistory(cache:cache, clock:clock,
    coolingDown:()=>false,
    loadSeason:(_,__) async => throw StateError('Unexpected season request'),
    loadDetails:(_) async => throw StateError('Unexpected detail request'));
}

void main() {
  test('five score-only verified fixtures run 100000 trials despite no shot statistics', () async {
    var tick=0;
    DateTime clock()=>cutoff.add(Duration(milliseconds:tick++));
    final cache=B92FixtureEvidenceCache();
    final rows=[for(var team=1;team<=10;team++) for(var i=0;i<6;i++)
      (observation(10000+team*100+i,team)..remove('statistics'))];
    cache.ingest(rows,observedAt:cutoff.subtract(const Duration(days:1)));
    final service=DailySimulatorRunService(history:DailySimulatorHistory(cache:cache,
      clock:clock,coolingDown:()=>false,loadSeason:(_,__) async=>[],loadDetails:(_) async=>[]),
      clock:clock,worker:(input) async=>simulateDailyFixture(input));
    final result=await service.run([for(var i=1;i<=5;i++) fixture(i)],enrich:false);
    expect(result.totalSimulations,100000);
    expect(result.reports.every((r)=>r.simulation.goalsOnly),isTrue);
    expect(result.reports.every((r)=>r.simulation.meanHomeShotsOnTarget.isNaN),isTrue);
    expect(result.skipped,isEmpty);
  });
  test('isolated worker runs exactly 20000 trials for each best-covered fixture', () async {
    final service = DailySimulatorRunService(history:history(()=>cutoff),clock:()=>cutoff);
    final calendar = [for(var i=1;i<=6;i++) fixture(i)];
    // Legacy operational fields must not affect evidence ranking or worker input.
    calendar.first.odd=999;
    calendar.first.smartScore=100;
    final progress = <String>[];
    final result = await service.run(calendar.reversed,enrich:false,onProgress:progress.add);
    expect(result.reports.map((r)=>r.candidate.match.fixtureId),[6,5,4,3,2]);
    expect(result.totalSimulations,100000);
    expect(result.remainingToTarget,0);
    expect(result.skipped,isEmpty);
    expect(result.evidence.seasonRequests+result.evidence.detailRequests,0);
    expect(progress.first,'Verifica storico disponibile');
    expect(progress.last,'Completate 5/5 partite');
    for (final report in result.reports) {
      expect(report.simulation.simulations,dailySimulationCount);
      expect(report.simulation.halftimeScores,isNotEmpty);
      expect(report.simulation.exactScores,isNotEmpty);
      expect(report.homeMatches,report.candidate.homeMatches);
      expect(report.awayMatches,report.candidate.awayMatches);
      expect(report.competitionMatches,report.candidate.competitionMatches);
    }
  });

  test('does not fill missing slots; predictions ignore odds and sibling fields', () async {
    final service = DailySimulatorRunService(history:history(()=>cutoff),clock:()=>cutoff,
      worker:(input) async => simulateDailyFixture(input));
    final match = fixture(1);
    final first = await service.run([match],enrich:false);
    match.odd=900;
    match.smartScore=100;
    match.homeWin=99;
    match.draw=1;
    match.awayWin=0;
    match.valueBet='1';
    final second = await service.run([match],enrich:false);
    expect(first.remainingToTarget,4);
    expect(second.totalSimulations,20000);
    expect(first.reports.single.simulation.probabilities,
      second.reports.single.simulation.probabilities);
  });

  test('rejects a report finishing after kickoff; no retroactive result', () async {
    var now = cutoff;
    final service = DailySimulatorRunService(history:history(()=>now),clock:()=>now,
      worker:(input) async {
        final report = simulateDailyFixture(input);
        now = input.kickoff;
        return report;
      });
    final result = await service.run([fixture(1)],enrich:false);
    expect(result.reports,isEmpty);
    expect(result.skipped.single.reason,DailySimulatorSkipReason.kickoffReached);
    expect(result.totalSimulations,0);
  });

  test('cancelled worker result is discarded and subsequent runs are allowed', () async {
    var cancel=false;
    var calls=0;
    final service = DailySimulatorRunService(history:history(()=>cutoff),clock:()=>cutoff,
      worker:(input) async {
        calls++;
        if (calls==1) cancel=true;
        return simulateDailyFixture(input);
      });
    final result = await service.run([fixture(1),fixture(2)],enrich:false,cancelled:()=>cancel);
    expect(result.cancelled,isTrue);
    expect(result.reports,isEmpty);
    expect(calls,1);
    cancel=false;
    final retry = await service.run([fixture(1)],enrich:false,cancelled:()=>cancel);
    expect(retry.reports.length,1);
    expect(retry.cancelled,isFalse);
  });
}
