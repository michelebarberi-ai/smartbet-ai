import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/scorer_candidate_service.dart';

void main() {
  test('more verified shots produce a higher over 0.5 estimate', () {
    final low = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: 2,
      minutes: 900,
      expectedMinutes: 82,
      position: 'Attacker',
      teamExpectedGoals: 1.5,
    );
    final high = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: 12,
      minutes: 900,
      expectedMinutes: 82,
      position: 'Attacker',
      teamExpectedGoals: 1.5,
    );
    expect(high.atLeastOne, greaterThan(low.atLeastOne));
    expect(high.atLeastTwo, greaterThan(low.atLeastTwo));
    expect(high.atLeastTwo, lessThan(high.atLeastOne));
  });

  test('minutes and confirmed bench status reduce the estimate', () {
    final starter = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: 8,
      minutes: 720,
      expectedMinutes: 82,
      position: 'Forward',
      teamExpectedGoals: 1.7,
    );
    final substitute = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: 8,
      minutes: 720,
      expectedMinutes: 27,
      position: 'Forward',
      teamExpectedGoals: 1.7,
      confirmedSubstitute: true,
    );
    expect(substitute.atLeastOne, lessThan(starter.atLeastOne));
  });

  test('invalid or absent evidence fails closed', () {
    final result = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: 1,
      minutes: 0,
      expectedMinutes: 82,
      position: 'Attacker',
      teamExpectedGoals: 1.5,
    );
    expect(result.lambda, 0);
    expect(result.atLeastOne, 0);
    expect(result.atLeastTwo, 0);
  });

  test('probabilities remain finite and internally coherent', () {
    final result = PlayerShotOnTargetModel.estimate(
      shotsOnTarget: 1000,
      minutes: 90,
      expectedMinutes: 90,
      position: 'Attacker',
      teamExpectedGoals: 20,
    );
    expect(result.lambda, inInclusiveRange(0, 2.8));
    expect(result.atLeastOne, inInclusiveRange(0, 1));
    expect(result.atLeastTwo, inInclusiveRange(0, 1));
    expect(result.atLeastTwo, lessThan(result.atLeastOne));
  });
}
