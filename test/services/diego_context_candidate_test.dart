import 'package:flutter_test/flutter_test.dart';
import '../../lib/ai/diego_context_candidate.dart';

final kickoff = DateTime.utc(2025, 6, 1, 18);
final cutoff = kickoff.subtract(const Duration(hours: 2));
DiegoNativeBaseline base({bool includesRest = false, DateTime? recorded}) =>
    DiegoNativeBaseline(fixtureId: 7, homeId: 1, awayId: 2,
      kickoff: kickoff, recordedAt: recorded ?? cutoff, inputsKnownAt: cutoff,
      homeExpectedGoals: 1.5, awayExpectedGoals: 1.5,
      restAlreadyIncluded: includesRest);

DiegoContextEvidence fact(int team, DiegoContextKind kind, {
  double? hours, String statement = 'documented observation',
  DiegoEvidenceStatus status = DiegoEvidenceStatus.documented,
  int fixture = 7, DateTime? observed, DateTime? published,
  String source = 'synthetic test source',
}) => DiegoContextEvidence(fixtureId: fixture, teamId: team,
  kind: kind, status: status, source: source, statement: statement,
  observedAt: observed ?? cutoff, publishedAt: published ?? cutoff,
  restHours: hours);

DiegoContextReview review(List<DiegoContextEvidence> facts, {
  bool includesRest = false,
}) => const DiegoContextCandidate().review(
  baseline: base(includesRest: includesRest), evidence: facts, asOf: cutoff)!;

void main() {
  test('missing context remains unknown, no fabricated adjustment', () {
    final r = review([]);
    expect(r.unknown.length, 2 * DiegoContextKind.values.length);
    expect(r.documented, isEmpty);
    expect(r.restScenarioApplied, isFalse);
    expect(r.restScenario.home, r.baseline.home);
    expect(r.baseline.home + r.baseline.draw + r.baseline.away,
      closeTo(1, 1e-12));
  });

  test('documented rest supports an explicit sensitivity scenario', () {
    final facts = [
      fact(1, DiegoContextKind.rest, hours: 48),
      fact(2, DiegoContextKind.rest, hours: 120),
      fact(1, DiegoContextKind.coachChange),
      fact(2, DiegoContextKind.seasonalObjective),
    ];
    final r = review(facts);
    expect(r.documented.length, 4);
    expect(r.restScenarioApplied, isTrue);
    expect(r.restScenario.home, lessThan(r.baseline.home));
    expect(r.restScenario.awayExpectedGoals, r.baseline.awayExpectedGoals);
    expect(r.restScenario.home + r.restScenario.draw + r.restScenario.away,
      closeTo(1, 1e-12));
    expect(review(facts.reversed.toList()).restScenario.home, r.restScenario.home);
    expect(review(facts, includesRest: true).restScenarioApplied, isFalse);
  });

  test('hypotheses and late or unrelated information never adjust the model', () {
    final r = review([
      fact(1, DiegoContextKind.rest, hours: 48,
        status: DiegoEvidenceStatus.hypothesis),
      fact(2, DiegoContextKind.rest, hours: 120),
      fact(1, DiegoContextKind.rest, hours: 48,
        observed: cutoff.add(const Duration(seconds: 1))),
      fact(1, DiegoContextKind.rest, hours: 48, fixture: 9),
      fact(99, DiegoContextKind.rest, hours: 48),
      fact(1, DiegoContextKind.rest, hours: 48, source: ''),
      fact(1, DiegoContextKind.rest, hours: 48,
        published: cutoff.add(const Duration(seconds: 1))),
      fact(1, DiegoContextKind.rest, hours: double.nan),
    ]);
    expect(r.documented.length, 1);
    expect(r.hypotheses.length, 1);
    expect(r.unknown, contains((1, DiegoContextKind.rest)));
    expect(r.restScenarioApplied, isFalse);
  });

  test('conflicting evidence is quarantined, not averaged or counted twice', () {
    final facts = [
      fact(1, DiegoContextKind.rest, hours: 48),
      fact(1, DiegoContextKind.rest, hours: 48),
      fact(1, DiegoContextKind.rest, hours: 72),
      fact(2, DiegoContextKind.rest, hours: 120),
    ];
    final r = review(facts);
    expect(r.conflicts, contains((1, DiegoContextKind.rest)));
    expect(r.documented.length, 1);
    expect(r.restScenarioApplied, isFalse);
    expect(review(facts.reversed.toList()).conflicts, r.conflicts);
  });

  test('no review at kickoff or with a future native baseline', () {
    const candidate = DiegoContextCandidate();
    expect(candidate.review(baseline: base(), evidence: [], asOf: kickoff),
      isNull);
    expect(candidate.review(
      baseline: base(recorded: cutoff.add(const Duration(minutes: 1))),
      evidence: [], asOf: cutoff), isNull);
  });
}
