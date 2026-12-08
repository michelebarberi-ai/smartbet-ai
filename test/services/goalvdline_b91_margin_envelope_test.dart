import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket.dart';
import 'package:smartbet_ai_new/services/goalvdline_intermarket_constraints.dart';
import 'package:smartbet_ai_new/services/personal_coupon_store.dart';

void main() {
  const engine = GoalVdLineIntermarketConstraints();
  final at = DateTime.utc(2026, 12, 8, 12);
  IntermarketSnapshot snapshot(IntermarketPair over15, List<double> over25) =>
      IntermarketSnapshot(fixtureId: 1, bookmakerId: 8, bookmaker: 'Demo',
        updatedAt: at, pairs: {IntermarketMarket.over15: over15},
        additional: {'O/U 2.5': IntermarketQuoteGroup(
          ['OVER 2.5', 'UNDER 2.5'], over25)});

  test('small normalized discrepancy can be explained by margin envelopes', () {
    final s = snapshot(const IntermarketPair(1.50, 2.50), [1.45, 2.60]);
    expect(engine.analyze(s).unavailable, isNotNull);
    final study = engine.analyze(s, marginEnvelope: true);
    expect(study.unavailable, isNull);
    expect(study.marginEnvelope, isTrue);
    expect(study.ranges, isNotEmpty);
    for (final r in study.ranges.values) {
      expect(r.lower, inInclusiveRange(0, 1));
      expect(r.upper, inInclusiveRange(r.lower, 1));
    }
  });

  test('genuine incompatible totals remain unavailable with margin', () {
    final s = snapshot(const IntermarketPair(2, 2), [1.25, 5]);
    final study = engine.analyze(s, marginEnvelope: true);
    expect(study.unavailable, isNotNull);
    expect(study.ranges, isEmpty);
  });

  test('zero-margin inputs preserve exact bounds', () {
    final s = IntermarketSnapshot(fixtureId: 1, bookmakerId: 8,
      bookmaker: 'Demo', updatedAt: at, pairs: {},
      additional: {'1X2': IntermarketQuoteGroup(['1', 'X', '2'], [2, 4, 4])});
    final study = engine.analyze(s, marginEnvelope: true);
    expect(study.unavailable, isNull);
    expect(study.ranges['1X']!.lower, closeTo(.75, 1e-8));
    expect(study.ranges['1X']!.upper, closeTo(.75, 1e-8));
  });

  test('margin study is saved distinctly from exact and historical research', () {
    final r = PersonalResearchObservation(fixtureId: '1', match: 'A – B',
      market: '1X', method: 'IntermarketMargin', bookmaker: 'Demo',
      country: 'Asia', league: 'AFC', kickoffAt: at.add(const Duration(hours: 2)),
      quotedAt: at, lower: .55, upper: .7);
    expect(r.valid, isTrue);
    expect(r.historical, isFalse);
    expect(r.canSave(at), isTrue);
    expect(PersonalResearchObservation.fromJson(r.toJson()).method, 'IntermarketMargin');
  });
}
