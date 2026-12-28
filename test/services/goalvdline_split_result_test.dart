import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/ai/goalvdline_split_result.dart';

GoalVdLineSignInputs evidence(
  double home, {
  double over = .45,
  bool goals = false,
}) => GoalVdLineSignInputs.from(
  signs: [home, .25, .75 - home],
  over25: over,
  bothScore: .55,
  goalPrior: goals ? [.35, .3, .35] : null,
)!;

List<GoalVdLineSignExample> samples() => [
  for (var i = 0; i < 180; i++)
    (
      inputs: evidence([.25, .375, .5][i % 3], over: i.isEven ? .35 : .60),
      outcome: i % 3,
    ),
];

void main() {
  test('Invalid, partial or mixed vectors and sparse classes cannot fit', () {
    expect(
      GoalVdLineSignInputs.from(signs: [.5, .4, .4], over25: .5, bothScore: .4),
      isNull,
    );
    expect(
      GoalVdLineSignInputs.from(
        signs: [.5, .3, .2],
        over25: null,
        bothScore: .4,
      ),
      isNull,
    );
    expect(
      GoalVdLineSignInputs.from(
        signs: [.5, .3, .2],
        over25: .5,
        bothScore: double.nan,
      ),
      isNull,
    );
    expect(GoalVdLineSplitResult.fit(samples().take(99).toList()), isNull);
    expect(
      GoalVdLineSplitResult.fit(
        samples().where((r) => r.outcome != 1).toList(),
      ),
      isNull,
    );
    expect(
      GoalVdLineSplitResult.fit([
        ...samples(),
        (inputs: evidence(.4, goals: true), outcome: 0),
      ]),
      isNull,
    );
  });
  test(
    'Draw adjustment does not change the conditional winner, and mass is conserved',
    () {
      final model = GoalVdLineSplitResult.fit(samples())!;
      final low = model.predict(evidence(.44, over: .3))!,
          high = model.predict(evidence(.44, over: .7))!;
      for (final p in [
        low,
        high,
        model.predict(evidence(.75))!,
        model.predict(evidence(0))!,
      ]) {
        expect(p.every((v) => v.isFinite && v >= 0 && v <= 1), isTrue);
        expect(p.reduce((a, b) => a + b), closeTo(1, 1e-10));
      }
      expect(low.first / low.last, closeTo(high.first / high.last, 1e-10));
      expect(model.predict(evidence(.44, goals: true)), isNull);
    },
  );
  test(
    'Repeated inputs stay finite, deterministic and learn the draw rate',
    () {
      final inputs = evidence(.38);
      List<double> estimate(int draws) => GoalVdLineSplitResult.fit([
        for (var i = 0; i < 160; i++)
          (inputs: inputs, outcome: i < draws ? 1 : (i.isOdd ? 0 : 2)),
      ])!.predict(inputs)!;
      expect(estimate(70)[1], greaterThan(estimate(20)[1]));
      expect(estimate(70), estimate(70));
    },
  );
}
