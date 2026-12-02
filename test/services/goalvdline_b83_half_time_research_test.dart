import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_observation_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_result_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_half_time_research.dart';

void main() {
  final asOf = DateTime.utc(2026, 12, 2);
  GoalVdLineExtraObservation sample(int id, {int league = 10,
      String market = '1T 1', bool future = false}) {
    final kickoff = asOf.subtract(Duration(days: 1 + id % 10, hours: 8));
    return GoalVdLineExtraObservation(
      fixtureId: id, leagueId: league, league: 'Test', country: 'Test',
      market: market, probability: 0.5,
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
  const service = GoalVdLineHalfTimeResearch();
  test('insufficient sample, duplicates and future evidence do not qualify', () {
    final records = [
      for (var id = 1; id <= 29; id++) sample(id),
      sample(1, market: '2T 2'),
      sample(30, future: true),
      sample(31, league: 11),
    ];
    expect(service.profile(records, leagueId: 10, fixtureId: 100,
        asOf: asOf), isNull);
  });
  test('regularized share uses distinct previously verified fixtures', () {
    final records = [
      for (var id = 1; id <= 30; id++) sample(id),
      sample(1, market: '2T 2'),
      sample(31, future: true),
      sample(32, league: 11),
      sample(100),
    ];
    final profile = service.profile(records, leagueId: 10, fixtureId: 100,
        asOf: asOf)!;
    expect(profile.fixtures, 30);
    expect(profile.goals, 90);
    expect(profile.firstHalfShare, closeTo(78 / 130, 1e-10));
  });
  test('B82 and B83 model observations retain separate keys and serialization', () {
    final original = sample(1);
    final raw = original.toJson();
    raw['version'] = GoalVdLineExtraObservation.empiricalHalfVersion;
    final shadow = GoalVdLineExtraObservation.fromJson(raw)!;
    expect(shadow.key, isNot(original.key));
    expect(shadow.version, GoalVdLineExtraObservation.empiricalHalfVersion);
    expect(GoalVdLineExtraObservation.fromJson(original.toJson())!.key,
        original.key);
  });
}
