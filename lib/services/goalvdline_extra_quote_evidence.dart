import 'goalvdline_extra_goal_catalog.dart';
import 'goalvdline_extra_markets_odds_parser.dart';
import 'goalvdline_extra_markets_service.dart';

/// Read-only provider evidence, not odds inferred from a probability.
/// Kept out of the existing bestByOutcome map and official coupon logic.
class GoalVdLineExtraQuoteEvidence {
  final int fixtureId;
  final DateTime kickoff;
  final DateTime updatedAt;
  final String market;
  final int bookmakerId;
  final String bookmaker;
  final double odd;
  final String providerMarket;
  final String providerValue;

  const GoalVdLineExtraQuoteEvidence({
    required this.fixtureId, required this.kickoff, required this.updatedAt,
    required this.market, required this.bookmakerId, required this.bookmaker,
    required this.odd, required this.providerMarket, required this.providerValue,
  });

  bool isCurrent(DateTime now, DateTime expectedKickoff) =>
      kickoff == expectedKickoff.toUtc() && now.isBefore(kickoff) &&
      !updatedAt.isAfter(now) && updatedAt.isBefore(kickoff) &&
      now.difference(updatedAt) <= const Duration(minutes: 60);

  /// Explicit aliases only. Additional aliases need actual provider samples.
  /// Do not infer the period/team from a substring or a bet identifier.
  static String? marketFor(String name, String value) {
    final original = GoalVdLineExtraMarketsOddsParser.outcomeFor(
      betName: name, value: value,
    );
    if (original != null &&
        (GoalVdLineExtraMarketsService.firstHalfMarkets.contains(original) ||
         GoalVdLineExtraMarketsService.secondHalfMarkets.contains(original))) {
      return original;
    }
    final bet = name.trim().toLowerCase().replaceAll(RegExp(r'[_\s]+'), ' ');
    final label = value.trim().toLowerCase();
    const periods = <String, String>{
      'first half goals range': '1T', '1st half goals range': '1T',
      'second half goals range': '2T', '2nd half goals range': '2T',
      'home team total goals range': 'CASA',
      'away team total goals range': 'OSPITE',
    };
    final scope = periods[bet];
    if (scope != null) {
      final match = RegExp(r'^(\d+)\s*[-–]\s*(\d+)$').firstMatch(label);
      if (match == null) return null;
      final market = 'MULTIGOL $scope ${match.group(1)}-${match.group(2)}';
      return GoalVdLineExtraGoalCatalog.multigol.contains(market) ? market : null;
    }
    if (bet == 'half time/full time' || bet == 'half time / full time' ||
        bet == 'half time/full time result' || bet == 'ht/ft') {
      final parts = label.split('/');
      if (parts.length != 2) return null;
      String? code(String text) => switch (text.trim()) {
        'home' || '1' => '1', 'draw' || 'x' => 'X', 'away' || '2' => '2',
        _ => null,
      };
      final h = code(parts[0]), f = code(parts[1]);
      return h == null || f == null ? null : 'HTFT $h/$f';
    }
    if (bet == 'home team clean sheet' || bet == 'away team clean sheet') {
      if (label != 'yes' && label != 'no') return null;
      return 'RETE INVIOLATA ${bet.startsWith('home') ? 'CASA' : 'OSPITE'} ${label == 'yes' ? 'SI' : 'NO'}';
    }
    return null;
  }

  /// Parse a fixture envelope using exact fixture identity and explicit UTC
  /// offset. Reject stale, ambiguous, malformed and non-finite prices.
  static List<GoalVdLineExtraQuoteEvidence> parse({
    required Iterable<dynamic> rows,
    required int fixtureId,
    required DateTime now,
    required bool Function(String bookmaker) allowsBookmaker,
  }) {
    if (fixtureId <= 0) return const [];
    final found = <String, GoalVdLineExtraQuoteEvidence>{};
    final conflicts = <String>{};
    DateTime? timestamp(Object? value) {
      if (value is! String) return null;
      final time = DateTime.tryParse(value);
      return time != null && time.isUtc ? time : null;
    }
    for (final row in rows) {
      if (row is! Map || row['fixture'] is! Map ||
          row['fixture']['id'] != fixtureId) continue;
      final kickoff = timestamp(row['fixture']['date']);
      final updated = timestamp(row['update']);
      if (kickoff == null || updated == null ||
          !now.isBefore(kickoff) || updated.isAfter(now) ||
          !updated.isBefore(kickoff) ||
          now.difference(updated) > const Duration(minutes: 60)) continue;
      final books = row['bookmakers'];
      if (books is! List) continue;
      for (final book in books) {
        if (book is! Map || book['id'] is! int || book['id'] <= 0 ||
            book['name'] is! String || book['bets'] is! List) continue;
        final name = (book['name'] as String).trim();
        if (name.isEmpty || !allowsBookmaker(name)) continue;
        for (final bet in book['bets']) {
          if (bet is! Map || bet['name'] is! String || bet['values'] is! List) continue;
          for (final value in bet['values']) {
            if (value is! Map || value['value'] is! String ||
                value['suspended'] == true) continue;
            final market = marketFor(bet['name'], value['value']);
            if (market == null) continue;
            final price = double.tryParse(value['odd']?.toString() ?? '');
            if (price == null || !price.isFinite || price <= 1) continue;
            final item = GoalVdLineExtraQuoteEvidence(
              fixtureId: fixtureId, kickoff: kickoff, updatedAt: updated,
              market: market, bookmakerId: book['id'], bookmaker: name,
              odd: price, providerMarket: bet['name'], providerValue: value['value'],
            );
            final key = '$market|${item.bookmakerId}';
            final previous = found[key];
            if (previous != null &&
                (previous.odd != price || previous.kickoff != kickoff ||
                 previous.bookmaker != name)) {
              conflicts.add(key);
            } else if (previous == null || updated.isAfter(previous.updatedAt)) {
              found[key] = item;
            }
          }
        }
      }
    }
    for (final key in conflicts) {
      found.remove(key);
    }
    final list = found.values.toList()..sort((a, b) {
      final market = a.market.compareTo(b.market);
      return market != 0 ? market : a.bookmaker.compareTo(b.bookmaker);
    });
    return List.unmodifiable(list);
  }
}
