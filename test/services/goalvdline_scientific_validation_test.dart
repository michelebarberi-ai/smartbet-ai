import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import '../../lib/services/goalvdline_four_engine_study.dart';
import '../../lib/services/goalvdline_scientific_validation.dart';

GoalVdLineFourEngineObservation observation(int id, {
  bool hit = true, List<double> probabilities = const [.8, .6, .5, .7],
  DateTime? knownAt, DateTime? recordedAt,
}) {
  final kickoff = DateTime.utc(2025, 1, 1).add(Duration(days: id));
  return GoalVdLineFourEngineObservation(
    GoalVdLineFourEngineSnapshot(fixtureId: id, country: 'Italy',
      league: 'Serie A', market: 'OVER 2.5', kickoff: kickoff,
      recordedAt: recordedAt ?? kickoff.subtract(const Duration(hours: 1)),
      probabilities: probabilities, simulatorSource: 'smartBet'),
    hit, knownAt ?? kickoff.add(const Duration(hours: 2)));
}

void main() {
  const validation = GoalVdLineScientificValidation();
  final cutoff = DateTime.utc(2026);
  test('paired native metrics, bins and no fabricated reference', () {
    final report = validation.evaluate([
      observation(1), observation(2, hit: false),
    ], asOf: cutoff).single;
    expect(report.all.first.samples, 2);
    expect(report.all.first.brier, closeTo(.34, 1e-12));
    expect(report.all.first.logLoss, closeTo(
      -(math.log(.8) + math.log(.2)) / 2, 1e-12));
    expect(report.all.first.calibrationGap, closeTo(.3, 1e-12));
    expect(report.all.first.bins[8].samples, 2);
    expect(report.reference.samples, 0);
    expect(report.reference.brier, isNull);
    expect(report.referenceCoverage, 0);
  });
  test('reference only uses past known outcomes, same events for all engines', () {
    final rows = List.generate(31, (i) => observation(i + 1));
    final report = validation.evaluate(rows.reversed, asOf: cutoff).single;
    expect(report.reference.samples, 1);
    expect(report.reference.meanProbability, closeTo(31 / 32, 1e-12));
    expect(report.paired.every((m) => m.samples == 1), isTrue);
    expect(report.referenceCoverage, closeTo(1 / 31, 1e-12));
    final lastPrediction = rows.last.snapshot.recordedAt;
    rows[0] = observation(1, knownAt: lastPrediction);
    final delayed = validation.evaluate(rows, asOf: cutoff).single;
    expect(delayed.reference.samples, 0);
  });
  test('rejects future outcomes, late predictions and conflicting duplicates', () {
    final valid = observation(1);
    final report = validation.evaluate([
      valid, valid, observation(2), observation(2, hit: false),
      observation(3, knownAt: cutoff.add(const Duration(days: 1))),
      observation(4, recordedAt: DateTime.utc(2025, 1, 6)),
    ], asOf: cutoff).single;
    expect(report.all.first.samples, 1);
    expect(report.distinctDays, 1);
  });
  test('endpoint log loss is finite; empty data produces no result', () {
    final result = validation.evaluate([
      observation(1, probabilities: const [0, 1, 0, 1]),
    ], asOf: cutoff).single;
    expect(result.all.first.logLoss!.isFinite, isTrue);
    expect(result.all.first.brier, 1);
    expect(result.all[1].bins[9].samples, 1);
    expect(validation.evaluate([], asOf: cutoff), isEmpty);
  });
}
