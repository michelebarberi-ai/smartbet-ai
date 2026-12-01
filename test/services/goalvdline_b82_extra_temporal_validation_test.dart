import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_result_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_observation_store.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_temporal_validation.dart';

void main() {
  const service = GoalVdLineExtraTemporalValidation();
  final start = DateTime.utc(2026, 8, 1, 15);
  final asOf = start.add(const Duration(days: 60));

  List<GoalVdLineExtraObservation> history({bool late = false}) {
    return [
      for (var day = 0; day < 30; day++)
        for (var i = 0; i < 10; i++)
          GoalVdLineExtraObservation(
            fixtureId: day * 10 + i + 1,
            leagueId: 135, league: 'Serie A', country: 'Italia',
            market: '1T X', probability: 0.8,
            kickoff: start.add(Duration(days: day)),
            recordedAt: start.add(Duration(days: day, hours: -1)),
            resolvedAt: start.add(Duration(
              days: late && day < 21 ? 40 : day, hours: 5)),
            correct: i < 5,
            verified: GoalVdLineVerifiedExtraOutcome(
              homeAtHalfTime: i < 5 ? 0 : 1,
              awayAtHalfTime: 0,
              homeAtFullTime: 2, awayAtFullTime: 1,
            ),
          ),
    ];
  }

  test('B82: fixed chronological holdout reports raw, calibrated and reference loss', () {
    final report = service.evaluate(history(), market: '1T X',
        leagueId: 135, asOf: asOf);
    expect(report.trainingCount, 210);
    expect(report.testCount, 90);
    expect(report.trainingDays, 21);
    expect(report.testDays, 9);
    expect(report.rawBrier, closeTo(0.34, 1e-8));
    expect(report.baselineBrier, closeTo(0.25, 1e-8));
    expect(report.calibratedBrier!, lessThan(report.rawBrier!));
  });

  test('B82: no leakage from results unknown at first test prediction', () {
    final report = service.evaluate(history(late: true), market: '1T X',
        leagueId: 135, asOf: asOf);
    expect(report.trainingCount, 0);
    expect(report.calibratedBrier, isNull);
  });

  test('B82: no promotion from sparse or mixed-market samples', () {
    expect(service.evaluate(history().take(11), market: '1T X',
        leagueId: 135, asOf: asOf).rawBrier, isNull);
    expect(service.evaluate(history(), market: '1T X',
        leagueId: 140, asOf: asOf).rawBrier, isNull);
    expect(service.evaluate(history(), market: '2T X',
        leagueId: 135, asOf: asOf).rawBrier, isNull);
  });

  test('B82: duplicates do not inflate held-out sample', () {
    final rows = history();
    final report = service.evaluate([...rows, ...rows], market: '1T X',
        leagueId: 135, asOf: asOf);
    expect(report.trainingCount, 210);
    expect(report.testCount, 90);
  });
}
