import '../models/match_model.dart';
import 'odds_service.dart';
import 'goalvdline_quote_lab.dart';

/// Read-only bridge. Uses the provider's complete single-book reference,
/// not the three best prices across different bookmakers. No network call.
class GoalVdLineQuoteLabCachedInput {
  // API-Football pre-match odds update approximately every three hours.
  // Allow one hour of tolerance for research display only. Collection keeps
  // the original 30-minute requirement; this does not certify live prices.
  static const researchMaxAge = Duration(hours: 4);
  static const collectionMaxAge = Duration(minutes: 30);
  final int fixtureId;
  final String matchLabel, bookmaker;
  final DateTime kickoff, updatedAt;
  final QuoteLabOdds odds;
  const GoalVdLineQuoteLabCachedInput._({
    required this.fixtureId,required this.matchLabel,required this.bookmaker,
    required this.kickoff,required this.updatedAt,required this.odds});
  static GoalVdLineQuoteLabCachedInput? fromMarket({
    required MatchModel match,required BookmakerOdds? market,required DateTime now,
    Duration maxAge = collectionMaxAge}){
    final kickoff=DateTime.tryParse(match.date)?.toUtc(),updated=market?.updatedAt?.toUtc();
    final status=match.statusShort.trim().toUpperCase();
    if(market==null || kickoff==null || updated==null ||
      (status.isNotEmpty && status!='NS') ||
      !now.isBefore(kickoff) || !updated.isBefore(kickoff) || updated.isAfter(now) ||
      now.difference(updated)>=maxAge ||
      market.fixtureId!=match.fixtureId || match.fixtureId<=0 ||
      market.bookmakerId<=0 || market.bookmakerName.trim().isEmpty)return null;
    final odds=QuoteLabOdds(market.homeOdd,market.drawOdd,market.awayOdd);
    if(!odds.valid)return null;
    return GoalVdLineQuoteLabCachedInput._(fixtureId:match.fixtureId,
      matchLabel:'${match.homeTeam} - ${match.awayTeam}',
      bookmaker:'${market.bookmakerName.trim()} #${market.bookmakerId}',
      kickoff:kickoff,updatedAt:updated,odds:odds);
  }
  /// Research only: prefer the newest admissible single-book snapshot,
  /// rather than the coupon reference chosen for its low margin.
  static GoalVdLineQuoteLabCachedInput? fromResearchMarket({
    required MatchModel match, required MatchOdds? market, required DateTime now,
  }) {
    if (market == null || market.fixtureId != match.fixtureId) return null;
    final candidates = <GoalVdLineQuoteLabCachedInput>[];
    for (final book in [market.referenceMarket, ...market.singleBookMarkets]) {
      final input = fromMarket(match: match, market: book, now: now,
        maxAge: researchMaxAge);
      if (input != null) candidates.add(input);
    }
    candidates.sort((a,b) {
      final date = b.updatedAt.compareTo(a.updatedAt);
      return date != 0 ? date : a.bookmaker.compareTo(b.bookmaker);
    });
    return candidates.isEmpty ? null : candidates.first;
  }

  static String researchFailure({required MatchModel match, required MatchOdds? market,
      required DateTime now, OddsLookupDiagnostic? diagnostic}) {
    if (market == null) {
      switch (diagnostic?.status) {
        case OddsLookupStatus.noItalianBookmakers:
          return 'Nessun bookmaker compatibile con il filtro Italia.';
        case OddsLookupStatus.noFeedRows:
        case OddsLookupStatus.noBookmakers:
          return 'Nessuna quota restituita dal feed.';
        case OddsLookupStatus.available:
        case OddsLookupStatus.unsupportedMarkets:
          return 'Terna 1X2 dello stesso bookmaker assente.';
        default:
          return 'Feed quote non disponibile (${diagnostic?.status.name ?? 'nessuna risposta'}).';
      }
    }
    final books = [market.referenceMarket, ...market.singleBookMarkets];
    if (books.every((b) => b.updatedAt == null)) return 'Data di aggiornamento mancante.';
    final validDates = books.map((b) => b.updatedAt).whereType<DateTime>()
      .where((d) => !d.isAfter(now)).toList();
    if (validDates.isNotEmpty && validDates.every((d) => now.difference(d) >= researchMaxAge)) {
      return 'Ultimo aggiornamento del feed oltre 4 ore: dato non utilizzabile.';
    }
    return 'Terna o data non valida per la ricerca pre-partita.';
  }

  static GoalVdLineQuoteLabCachedInput? fromCache(MatchModel match,{
    required bool italianBookmakerOnly,DateTime? now}){
    final clock=now??DateTime.now();
    return fromMarket(match:match,now:clock,
      market:OddsService.peekCachedFixtureOdds(fixtureId:match.fixtureId,
        italianBookmakerOnly:italianBookmakerOnly,now:clock)?.matchWinner?.referenceMarket);
  }
}
