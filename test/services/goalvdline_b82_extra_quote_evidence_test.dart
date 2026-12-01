import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_quote_evidence.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1, 18);
  final kickoff = now.add(const Duration(hours: 2));
  Map<String, dynamic> row({
    int id = 42, String bookmaker = 'Sisal',
    String market = 'First Half Winner', String value = 'Draw',
    Object price = '2.10', DateTime? update,
  }) => {
    'fixture': {'id': id, 'date': kickoff.toIso8601String()},
    'update': (update ?? now.subtract(const Duration(minutes: 5))).toIso8601String(),
    'bookmakers': [
      {'id': 8, 'name': bookmaker, 'bets': [
        {'name': market, 'values': [{'value': value, 'odd': price}]},
      ]},
    ],
  };
  List<GoalVdLineExtraQuoteEvidence> parse(List<dynamic> rows) =>
      GoalVdLineExtraQuoteEvidence.parse(rows: rows, fixtureId: 42, now: now,
        allowsBookmaker: (name) => name == 'Sisal');

  test('explicit market identities and no inferred combo or period', () {
    final items = parse([
      row(), row(market: 'Second Half Winner', value: 'Home'),
      row(market: 'Half Time/Full Time', value: 'Draw/Home'),
      row(market: 'First Half Goals Range', value: '1-3'),
      row(market: 'Home Team Clean Sheet', value: 'Yes'),
      row(market: 'Match Winner', value: 'Home'),
      row(market: 'Total Goals Range', value: '1-3'),
      row(market: 'Bet Builder', value: 'Draw/Home'),
      row(market: 'First Goal', value: 'Home'),
    ]);
    expect(items.map((q) => q.market).toSet(), {
      '1T X', '2T 1', 'HTFT X/1', 'MULTIGOL 1T 1-3', 'RETE INVIOLATA CASA SI',
    });
    expect(items.every((q) => q.isCurrent(now, kickoff)), isTrue);
    expect(items.first.isCurrent(now, kickoff.add(const Duration(days: 1))), isFalse);
    expect(items.first.isCurrent(kickoff, kickoff), isFalse);
  });

  test('stale future malformed wrong fixture and excluded bookmaker are rejected', () {
    expect(parse([
      row(id: 99), row(bookmaker: 'Other'), row(price: 'NaN'),
      row(price: 'Infinity'), row(price: '1'),
      row(update: now.subtract(const Duration(minutes: 61))),
      row(update: now.add(const Duration(minutes: 1))),
      row()..['update'] = '2026-12-01T17:55:00',
    ]), isEmpty);
  });

  test('contradictory duplicate quotes are not selected', () {
    expect(parse([row(), row(price: '3.0')]), isEmpty);
    expect(parse([row(), row()]).length, 1);
  });
}
