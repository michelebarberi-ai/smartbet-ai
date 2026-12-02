import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_observation_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_result_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_team_half_research.dart';

void main() {
  final asOf = DateTime.utc(2026, 12, 2);
  GoalVdLineExtraObservation sample(int id, int? home, int? away,
      {bool future = false, String market = '1T 1'}) {
    final kickoff = asOf.subtract(Duration(days: id + 1));
    return GoalVdLineExtraObservation(
      fixtureId: id, leagueId: 10, league: 'Test', country: 'Test',
      homeTeamId: home, awayTeamId: away, market: market, probability: 0.5,
      kickoff: kickoff, recordedAt: kickoff.subtract(const Duration(hours: 1)),
      resolvedAt: future ? asOf.add(const Duration(hours: 1))
          : kickoff.add(const Duration(hours: 4)),
      correct: true,
      verified: const GoalVdLineVerifiedExtraOutcome(
        homeAtHalfTime: 2, awayAtHalfTime: 0,
        homeAtFullTime: 2, awayAtFullTime: 1,
      ),
    );
  }
  GoalVdLineTeamHalfProfile? profile(List<GoalVdLineExtraObservation> records) =>
      const GoalVdLineTeamHalfResearch().profile(records, homeId: 1, awayId: 2,
          fixtureId: 100, leagueId: 10, asOf: asOf, prior: 0.45);
  final records = [
    for (var i = 1; i <= 5; i++) sample(i, 1, 10 + i),
    for (var i = 6; i <= 10; i++) sample(i, 10 + i, 2),
  ];
  test('venue-specific shares use verified distinct historical fixtures', () {
    final result = profile([...records, sample(1, 1, 11),
      sample(11, 2, 1), sample(12, 1, 2, future: true)])!;
    expect(result.homeMatches, 5);
    expect(result.awayMatches, 5);
    expect(result.homeShare, closeTo(33.5 / 50, 1e-10));
    expect(result.awayShare, closeTo(13.5 / 40, 1e-10));
  });
  test('missing venue coverage and old records without team IDs stay N/D', () {
    expect(profile([...records.take(9), sample(20, null, null)]), isNull);
    final old = sample(20, null, null);
    expect(GoalVdLineExtraObservation.fromJson(old.toJson())!.homeTeamId, isNull);
    expect(GoalVdLineExtraObservation.fromJson(records.first.toJson())!.homeTeamId, 1);
  });
}
