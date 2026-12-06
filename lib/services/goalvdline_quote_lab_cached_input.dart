import '../models/match_model.dart';
import 'odds_service.dart';
import 'goalvdline_quote_lab.dart';

/// Read-only bridge. Uses the provider's complete single-book reference,
/// not the three best prices across different bookmakers. No network call.
class GoalVdLineQuoteLabCachedInput {
  final int fixtureId;
  final String matchLabel, bookmaker;
  final DateTime kickoff, updatedAt;
  final QuoteLabOdds odds;
  const GoalVdLineQuoteLabCachedInput._({
    required this.fixtureId,required this.matchLabel,required this.bookmaker,
    required this.kickoff,required this.updatedAt,required this.odds});
  static GoalVdLineQuoteLabCachedInput? fromMarket({
    required MatchModel match,required BookmakerOdds? market,required DateTime now}){
    final kickoff=DateTime.tryParse(match.date)?.toUtc(),updated=market?.updatedAt?.toUtc();
    final status=match.statusShort.trim().toUpperCase();
    if(market==null || kickoff==null || updated==null ||
      (status.isNotEmpty && status!='NS') ||
      !now.isBefore(kickoff) || !updated.isBefore(kickoff) || updated.isAfter(now) ||
      now.difference(updated)>=const Duration(minutes:30) ||
      market.fixtureId!=match.fixtureId || match.fixtureId<=0 ||
      market.bookmakerId<=0 || market.bookmakerName.trim().isEmpty)return null;
    final odds=QuoteLabOdds(market.homeOdd,market.drawOdd,market.awayOdd);
    if(!odds.valid)return null;
    return GoalVdLineQuoteLabCachedInput._(fixtureId:match.fixtureId,
      matchLabel:'${match.homeTeam} - ${match.awayTeam}',
      bookmaker:'${market.bookmakerName.trim()} #${market.bookmakerId}',
      kickoff:kickoff,updatedAt:updated,odds:odds);
  }
  static GoalVdLineQuoteLabCachedInput? fromCache(MatchModel match,{
    required bool italianBookmakerOnly,DateTime? now}){
    final clock=now??DateTime.now();
    return fromMarket(match:match,now:clock,
      market:OddsService.peekCachedFixtureOdds(fixtureId:match.fixtureId,
        italianBookmakerOnly:italianBookmakerOnly,now:clock)?.matchWinner?.referenceMarket);
  }
}
