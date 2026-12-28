import 'goalvdline_quote_policy.dart';
import 'odds_service.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

typedef MarketPrice = ({double odd, String? bookmaker});
typedef QuotedForecast = ({
  String market,
  double probability,
  MarketPrice price,
});

/// The input distributions are already computed. Prices only control
/// eligibility, never the order, model probability or the official pick.
class GoalVdLineQuotedMarkets {
  const GoalVdLineQuotedMarkets({
    required this.fixtureId,
    this.catalogue,
    this.explicitMarket,
    this.explicitOdd,
    this.explicitBookmaker,
  });

  final int fixtureId;
  final FixtureMarketOdds? catalogue;
  final String? explicitMarket;
  final double? explicitOdd;
  final String? explicitBookmaker;

  MarketPrice? priceFor(String market) {
    final observed = observedFor(market);
    return GoalVdLineQuotePolicy.isPlayable(observed?.odd) ? observed : null;
  }

  /// Real low prices are retained as a separate diagnostic category.
  MarketPrice? observedFor(String market) {
    final key = normalizeAnalysisMarket(market);
    if (fixtureId <= 0 || key.isEmpty || key == 'N/D') return null;
    // A price supplied by the screen takes precedence, even when too low.
    if (explicitOdd != null &&
        key == normalizeAnalysisMarket(explicitMarket ?? '')) {
      if (!explicitOdd!.isFinite || explicitOdd! <= 1) return null;
      return (odd: explicitOdd!, bookmaker: explicitBookmaker);
    }
    if (catalogue?.fixtureId != fixtureId) return null;
    final quote = catalogue?.oddFor(key);
    if (quote == null ||
        normalizeAnalysisMarket(quote.outcome) != key ||
        !quote.odd.isFinite ||
        quote.odd <= 1) {
      return null;
    }
    return (odd: quote.odd, bookmaker: quote.bookmakerName);
  }

  /// SmartBet keeps its own audited selection. The other engines can
  /// expose a priced alternative using the existing 65% sports threshold.
  QuotedForecast? best(
    Map<String, double> estimates, {
    String? officialMarket,
  }) {
    final candidates =
        estimates.entries
            .where(
              (e) =>
                  e.value.isFinite &&
                  e.value > 0 &&
                  e.value <= 1 &&
                  (officialMarket == null
                      ? e.value >= 0.65
                      : normalizeAnalysisMarket(e.key) ==
                            normalizeAnalysisMarket(officialMarket)),
            )
            .toList()
          ..sort((a, b) {
            final order = b.value.compareTo(a.value);
            return order != 0 ? order : a.key.compareTo(b.key);
          });
    for (final entry in candidates) {
      final key = normalizeAnalysisMarket(entry.key);
      final price = priceFor(key);
      if (price == null) continue;
      if (SmartBetAnalysisMarketSettlement.evaluate(
            market: key,
            homeGoals: 0,
            awayGoals: 0,
          ) ==
          SmartBetAnalysisSettlement.unsupported) {
        continue;
      }
      return (market: key, probability: entry.value, price: price);
    }
    return null;
  }
}
