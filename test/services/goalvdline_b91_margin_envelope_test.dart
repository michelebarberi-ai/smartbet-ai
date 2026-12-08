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

  test('Al-Gharafa – Al-Nassr screenshot: Bet365 and Betfair', () {
    IntermarketQuoteGroup g(List<String> labels,List<double> odds) =>
      IntermarketQuoteGroup(labels,odds);
    IntermarketSnapshot fixture(int id,List<List<double>> base,
      List<List<double>> other,Map<int,List<double>> handicaps) {
      final names=['','OVER 2.5','OVER 3.5','OVER 4.5','CASA OVER 1.5',
        'CASA OVER 2.5','OSPITE OVER 1.5','OSPITE OVER 2.5'];
      return IntermarketSnapshot(fixtureId: 1,bookmakerId:id,
        bookmaker:'Demo $id',updatedAt:at,
        pairs:{for(var i=0;i<base.length;i++)
          IntermarketMarket.values[i]:IntermarketPair(base[i][0],base[i][1])},
        additional:{
          '1X2':g(['1','X','2'],other[0]),
          for(var i=1;i<other.length;i++)
            names[i]:g([names[i],names[i].replaceFirst('OVER','UNDER')],other[i]),
          for(final e in handicaps.entries)
            'HCP EURO CASA ${e.key}':g([
              'HCP EURO CASA ${e.key} 1','HCP EURO CASA ${e.key} X',
              'HCP EURO CASA ${e.key} 2'],e.value),
        });
    }
    final snapshots=[
      fixture(8,[[1.62,2.20],[1.07,7.50],[1.53,2.38],[1.03,10]],
        [[7,6.25,1.27],[1.25,3.75],[1.67,2.10],[2.50,1.50],
          [3.50,1.28],[8,1.06],[1.20,4.33],[1.62,2.20]],
        {-1:[19,11,1.08],1:[4,4.50,1.57],2:[2.25,4.33,2.38],
          3:[1.53,5,3.75],4:[1.25,7,7]}),
      fixture(3,[[1.53,2.38],[1.06,8.50],[1.44,2.63],[1.03,10]],
        [[8.50,6,1.20],[1.22,3.80],[1.65,2.20],[2.55,1.50],
          [3.25,1.29],[8.50,1.05],[1.17,4.50],[1.62,2.20]],
        {1:[3.75,4.50,1.57],2:[2.20,4.20,2.40]}),
    ];
    for(final s in snapshots){
      expect(engine.analyze(s).unavailable,isNotNull);
      final study=engine.analyze(s,marginEnvelope:true);
      expect(study.unavailable,isNull);
      expect(study.ranges,isNotEmpty);
      expect(study.ranges['1X'],isNotNull);
    }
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
