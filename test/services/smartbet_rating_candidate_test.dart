import 'package:flutter_test/flutter_test.dart';
import '../../lib/ai/smartbet_rating_candidate.dart';

final cutoff = DateTime.utc(2025, 3, 1);
SmartBetRatingResult row(int id, {int h = 1, int a = 2,
  int hg = 2, int ag = 0, String competition = 'league',
  DateTime? knownAt}) {
  final kickoff = DateTime.utc(2025, 1, 1).add(Duration(days: id));
  return SmartBetRatingResult(fixtureId: id, homeId: h, awayId: a,
    homeGoals: hg, awayGoals: ag, competition: competition, source: 'synthetic',
    kickoff: kickoff, knownAt: knownAt ?? kickoff.add(const Duration(hours: 3)),
    neutral: true);
}
List<SmartBetRatingResult> history() => List.generate(20, (i) => row(i + 1));

SmartBetRatingForecast? forecast(Iterable<SmartBetRatingResult> rows, {
  int h = 1, int a = 2, DateTime? asOf,
}) => const SmartBetRatingCandidate().predict(history: rows,
  fixtureId: 99, homeId: h, awayId: a, competition: 'league',
  kickoff: cutoff.add(const Duration(days: 1)), asOf: asOf ?? cutoff,
  neutral: true);

void main() {
  test('continuous distribution is normalized and internally coherent', () {
    final f = forecast(history())!;
    expect(f.homeWin + f.draw + f.awayWin, closeTo(1, 1e-12));
    expect(f.homeWin, greaterThan(f.awayWin));
    expect(f.homeExpectedGoals, greaterThan(f.awayExpectedGoals));
    expect(f.over15, greaterThan(f.over25));
    expect(f.bothScore, inInclusiveRange(0, 1));
    expect(f.homeSamples, 20);
    final reverse = forecast(history(), h: 2, a: 1)!;
    expect(reverse.awayWin, closeTo(f.homeWin, 1e-12));
    expect(reverse.draw, closeTo(f.draw, 1e-12));
    final changed = history()..[19] = row(20, hg: 1, ag: 1);
    expect(forecast(changed)!.homeWin, lessThan(f.homeWin));
  });
  test('future, target and out-of-scope results cannot leak', () {
    final base = forecast(history())!;
    final extra = [...history(),
      row(21, knownAt: cutoff, hg: 0, ag: 9),
      row(99, hg: 0, ag: 9),
      row(22, competition: 'other', hg: 0, ag: 9)];
    expect(forecast(extra)!.homeWin, base.homeWin);
    expect(forecast(extra.reversed)!.homeWin, base.homeWin);
    expect(forecast(extra, asOf: cutoff.add(const Duration(days: 1))), isNull);
  });
  test('sparse, disconnected or conflicting evidence fails closed', () {
    expect(forecast(history().take(19)), isNull);
    expect(forecast([...history(), row(1, hg: 0, ag: 4)]), isNull);
    final disconnected = List.generate(20, (i) =>
      i < 10 ? row(i + 1, a: 3) : row(i + 1, h: 2, a: 4));
    expect(forecast(disconnected), isNull);
    expect(forecast(history(), h: 4), isNull);
  });
  test('opponent strength matters, not just raw win count', () {
    final rows = <SmartBetRatingResult>[
      for (var i = 1; i <= 15; i++) row(i, h: 3, a: 4),
      for (var i = 16; i <= 20; i++) row(i, h: 1, a: 3),
      for (var i = 21; i <= 25; i++) row(i, h: 2, a: 4),
    ];
    final f = forecast(rows)!;
    expect(f.homeSamples, f.awaySamples);
    expect(f.homeRating, greaterThan(f.awayRating));
    expect(f.homeWin, greaterThan(f.awayWin));
  });
}
