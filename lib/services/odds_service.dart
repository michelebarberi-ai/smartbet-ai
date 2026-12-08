import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'smartbet_european_handicap_odds_parser.dart';
import 'smartbet_extra_markets_odds_parser.dart';
import 'goalvdline_extra_markets_odds_parser.dart';
import 'goalvdline_extra_quote_evidence.dart';
import 'goalvdline_intermarket.dart';
import 'smartbet_refundable_markets_odds_parser.dart';
import 'italian_bookmaker_market_filter.dart';

// ============================================================
// SINGOLA QUOTA MIGLIORE
// ============================================================

class BestOdd {
  final String outcome;
  final double odd;
  final int bookmakerId;
  final String bookmakerName;

  const BestOdd({
    required this.outcome,
    required this.odd,
    required this.bookmakerId,
    required this.bookmakerName,
  });
}

// ============================================================
// MERCATO COMPLETO DI UN BOOKMAKER - 1X2
// ============================================================

class BookmakerOdds {
  final int fixtureId;
  final int bookmakerId;
  final String bookmakerName;
  final double homeOdd;
  final double drawOdd;
  final double awayOdd;
  final DateTime? updatedAt;

  const BookmakerOdds({
    required this.fixtureId,
    required this.bookmakerId,
    required this.bookmakerName,
    required this.homeOdd,
    required this.drawOdd,
    required this.awayOdd,
    required this.updatedAt,
  });

  bool get isComplete => homeOdd > 1 && drawOdd > 1 && awayOdd > 1;

  double get rawHomeProbability => homeOdd > 1 ? 1 / homeOdd : 0;
  double get rawDrawProbability => drawOdd > 1 ? 1 / drawOdd : 0;
  double get rawAwayProbability => awayOdd > 1 ? 1 / awayOdd : 0;

  double get overround {
    if (!isComplete) return 0;
    return rawHomeProbability + rawDrawProbability + rawAwayProbability;
  }

  double get bookmakerMargin {
    if (!isComplete) return 0;
    return overround - 1;
  }

  double get fairHomeProbability =>
      overround > 0 ? rawHomeProbability / overround : 0;

  double get fairDrawProbability =>
      overround > 0 ? rawDrawProbability / overround : 0;

  double get fairAwayProbability =>
      overround > 0 ? rawAwayProbability / overround : 0;
}

// ============================================================
// RISULTATO COMPLETO 1X2
// ============================================================

class MatchOdds {
  final int fixtureId;
  final BookmakerOdds referenceMarket;
  final List<BookmakerOdds> singleBookMarkets;
  final BestOdd bestHome;
  final BestOdd bestDraw;
  final BestOdd bestAway;
  final int bookmakerCount;

  const MatchOdds({
    required this.fixtureId,
    required this.referenceMarket,
    this.singleBookMarkets = const [],
    required this.bestHome,
    required this.bestDraw,
    required this.bestAway,
    required this.bookmakerCount,
  });

  bool get isComplete =>
      referenceMarket.isComplete &&
      bestHome.odd > 1 &&
      bestDraw.odd > 1 &&
      bestAway.odd > 1;

  double get overround => referenceMarket.overround;
  double get bookmakerMargin => referenceMarket.bookmakerMargin;
  double get fairHomeProbability => referenceMarket.fairHomeProbability;
  double get fairDrawProbability => referenceMarket.fairDrawProbability;
  double get fairAwayProbability => referenceMarket.fairAwayProbability;
}

// ============================================================
// QUOTE MULTI-MERCATO SMARTBET
// ============================================================

class FixtureMarketOdds {
  final int fixtureId;
  final MatchOdds? matchWinner;
  final Map<String, BestOdd> bestByOutcome;
  final int bookmakerCount;
  final List<GoalVdLineExtraQuoteEvidence> extraQuoteEvidence;
  final List<IntermarketSnapshot> intermarketSnapshots;
  final String? intermarketDiagnostic;

  const FixtureMarketOdds({
    required this.fixtureId,
    required this.matchWinner,
    required this.bestByOutcome,
    required this.bookmakerCount,
    this.extraQuoteEvidence = const [],
    this.intermarketSnapshots = const [],
    this.intermarketDiagnostic,
  });

  BestOdd? oddFor(String outcome) {
    final key = _normalizeOutcomeStatic(outcome);
    return bestByOutcome[key];
  }

  static String _normalizeOutcomeStatic(String value) {
    return value
        .trim()
        .toUpperCase()
        .replaceAll('OVER ', 'OVER ')
        .replaceAll('UNDER ', 'UNDER ');
  }
}

/// Why a fixture's real pre-match quotes did not reach the coupon.
enum OddsLookupStatus {
  available,
  noFeedRows,
  noBookmakers,
  noItalianBookmakers,
  unsupportedMarkets,
  invalidPayload,
  providerError,
  upstreamUnavailable,
  quotaOrRateLimit,
  providerCooldownActive,
  networkError,
  proxyConfigurationError,
  proxyAccessDenied,
  proxyRouteUnavailable,
}

class OddsLookupDiagnostic {
  final OddsLookupStatus status;
  final int bookmakerCount;
  final int recognizedMarketCount;
  final int? httpStatus;

  const OddsLookupDiagnostic({
    required this.status,
    this.bookmakerCount = 0,
    this.recognizedMarketCount = 0,
    this.httpStatus,
  });
}

// ============================================================
// ODDS SERVICE
// ============================================================

class OddsService {
  final http.Client _client;
  final DateTime Function() _now;

  OddsService({http.Client? client, DateTime Function()? now})
      : _client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  static final Map<String, FixtureMarketOdds?> _marketCache = {};
  static final Map<String, DateTime> _marketCacheTime = {};
  static final Map<String, OddsLookupDiagnostic> _marketCacheDiagnostics = {};
  // The Render proxy reports FOOTBALL_PROVIDER_COOLDOWN + Retry-After.
  // Share its bounded deadline across fixture lookups, so a second coupon
  // search cannot burn the same exhausted sports-provider budget.
  static DateTime? _providerCooldownUntil;
  final Map<String, OddsLookupDiagnostic> _lastLookupDiagnostics = {};

  static bool _isRateLimit(String body) {
    // Inspect the bounded error envelope, including nested API-SPORTS
    // diagnostics. Never display/retain a provider's raw response body.
    final sample = body.length > 4000 ? body.substring(0, 4000) : body;
    return RegExp(
      r'quota|rate.?limit|daily.?limit|too many requests|'
      r'requests.*(?:limit|reached|exceeded)|'
      r'limit.*requests|maximum.*requests|'
      r'you have reached.*requests',
      caseSensitive: false,
    ).hasMatch(sample);
  }

  static String? _safeProviderCode(String body) {
    // The backend exposes a short, non-secret machine code. Inspect
    // only a bounded response and never log raw JSON or API keys.
    if (body.length > 4096) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded['code']?.toString();
      }
    } on FormatException {
      // A non-JSON upstream response can still be classified by HTTP.
    }
    return null;
  }

  static OddsLookupStatus _httpFailureStatus(int status, String body) {
    final code = _safeProviderCode(body);
    if (code == 'FOOTBALL_PROVIDER_RATE_LIMIT' ||
        code == 'FOOTBALL_PROVIDER_COOLDOWN' ||
        status == 429 || _isRateLimit(body)) {
      return OddsLookupStatus.quotaOrRateLimit;
    }
    if (code == 'FOOTBALL_PROVIDER_KEY_MISSING' ||
        (status == 503 &&
            body.toUpperCase().contains('FOOTBALL_API_KEY NON CONFIGURATA'))) {
      return OddsLookupStatus.proxyConfigurationError;
    }
    if (status == 401 || status == 403) {
      return OddsLookupStatus.proxyAccessDenied;
    }
    if (status == 404) {
      return OddsLookupStatus.proxyRouteUnavailable;
    }
    return OddsLookupStatus.upstreamUnavailable;
  }

  String _lookupKey({
    required int fixtureId,
    String? bookmakerName,
    bool italianBookmakerOnly = false,
  }) {
    final selected = bookmakerName?.trim();
    final normalized = selected == null || selected.isEmpty
        ? '*'
        : _normalizeBookmaker(selected);
    return '$fixtureId|$normalized|${italianBookmakerOnly ? 'IT' : 'WORLD'}';
  }

  OddsLookupDiagnostic? diagnosticFor({
    required int fixtureId,
    String? bookmakerName,
    bool italianBookmakerOnly = false,
  }) {
    final key = _lookupKey(fixtureId: fixtureId,
      bookmakerName: bookmakerName,
      italianBookmakerOnly: italianBookmakerOnly);
    return _lastLookupDiagnostics[key] ?? _marketCacheDiagnostics[key];
  }

  void _setDiagnostic(String key, OddsLookupDiagnostic diagnostic) {
    _lastLookupDiagnostics[key] = diagnostic;
    _marketCacheDiagnostics[key] = diagnostic;
  }
  // Missing Sisal quotes must never remain missing until the app restarts.
  // Positive quotes also expire instead of becoming stale indefinitely.
  static const Duration _missingQuoteTtl = Duration(minutes: 10);
  static const Duration _availableQuoteTtl = Duration(minutes: 30);

  /// Read the all-bookmakers cache without HTTP or cache mutation.
  /// The caller must additionally check the exact market and quote freshness.
  static FixtureMarketOdds? peekCachedFixtureOdds({
    required int fixtureId,
    required bool italianBookmakerOnly,
    DateTime? now,
  }) {
    final key = '$fixtureId|*|${italianBookmakerOnly ? 'IT' : 'WORLD'}';
    final value = _marketCache[key];
    final captured = _marketCacheTime[key];
    if (value == null || captured == null) return null;
    final age = (now ?? DateTime.now()).difference(captured);
    return age.isNegative || age >= _availableQuoteTtl ? null : value;
  }

  // PATCH 02B FIX — cache distinta per fixture + bookmaker

  // ============================================================
  // COMPATIBILITÀ: 1X2
  // ============================================================

  Future<MatchOdds?> getMatchWinnerOdds({
    required int fixtureId,
    String? bookmakerName,
  }) async {
    final all = await getFixtureMarketOdds(
      fixtureId: fixtureId, bookmakerName: bookmakerName,
    );
    return all?.matchWinner;
  }

  // ============================================================
  // TUTTI I MERCATI UTILI A SMARTBET
  // ============================================================

  Future<FixtureMarketOdds?> getFixtureMarketOdds({
    required int fixtureId,
    String? bookmakerName,
    // B65: separa i mercati dei marchi con presenza italiana da quelli
    // del feed globale. Non e' una verifica di pubblicazione sul sito .it.
    bool italianBookmakerOnly = false,
  }) async {
    if (fixtureId <= 0) {
      return null;
    }

    final requestedBookmaker = bookmakerName?.trim();
    final normalizedBookmaker =
        requestedBookmaker == null || requestedBookmaker.isEmpty
        ? null
        : _normalizeBookmaker(requestedBookmaker);
    final cacheKey = _lookupKey(
      fixtureId: fixtureId,
      bookmakerName: requestedBookmaker,
      italianBookmakerOnly: italianBookmakerOnly,
    );

    if (_marketCache.containsKey(cacheKey)) {
      final cachedAt = _marketCacheTime[cacheKey];
      final ttl = _marketCache[cacheKey] == null
          ? _missingQuoteTtl
          : _availableQuoteTtl;
      final age = cachedAt == null ? null : _now().difference(cachedAt);
      if (age != null && !age.isNegative && age < ttl) {
        return _marketCache[cacheKey];
      }
      _marketCache.remove(cacheKey);
      _marketCacheTime.remove(cacheKey);
      _marketCacheDiagnostics.remove(cacheKey);
    }

    // A 503 cooldown is provider-wide, not an indication that a particular
    // fixture lacks odds. Respect it before creating a fresh HTTP request.
    final cooldown = _providerCooldownUntil;
    if (cooldown != null) {
      if (_now().isBefore(cooldown)) {
        _setDiagnostic(cacheKey, const OddsLookupDiagnostic(
          status: OddsLookupStatus.providerCooldownActive,
        ));
        return null;
      }
      _providerCooldownUntil = null;
    }

    final uri = Uri.parse(
      'https://smartbet-ai-y6gw.onrender.com/football/odds',
    ).replace(queryParameters: {'fixture': fixtureId.toString()});

    try {
      final response = await _client.get(uri)
          .timeout(const Duration(seconds: 18));

      if (response.statusCode != 200) {
        final status = _httpFailureStatus(response.statusCode, response.body);
        if (status == OddsLookupStatus.quotaOrRateLimit) {
          // The backend sends Retry-After (seconds) for its shared
          // protection circuit. Bound it to avoid a permanently stuck app.
          final retryAfter = int.tryParse(
            response.headers['retry-after'] ?? '',
          );
          final seconds = (retryAfter ?? 120).clamp(15, 1800).toInt();
          final until = _now().add(Duration(seconds: seconds));
          if (_providerCooldownUntil == null ||
              until.isAfter(_providerCooldownUntil!)) {
            _providerCooldownUntil = until;
          }
        }
        _setDiagnostic(cacheKey, OddsLookupDiagnostic(
          status: status,
          httpStatus: response.statusCode,
        ));
        return null;
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        _setDiagnostic(cacheKey, const OddsLookupDiagnostic(
          status: OddsLookupStatus.invalidPayload,
        ));
        return null;
      }

      final errors = decoded['errors'];

      if (errors is Map && errors.isNotEmpty) {
        // Do not display raw provider payloads, keys or credentials in UI.
        _setDiagnostic(cacheKey, OddsLookupDiagnostic(
          status: _isRateLimit(errors.toString())
              ? OddsLookupStatus.quotaOrRateLimit
              : OddsLookupStatus.providerError,
        ));
        debugPrint('ODDS API ERROR for fixture $fixtureId');
        return null;
      }

      final responseData = decoded['response'];

      if (responseData is! List || responseData.isEmpty) {
        _setDiagnostic(cacheKey, OddsLookupDiagnostic(
          status: responseData is List
              ? OddsLookupStatus.noFeedRows
              : OddsLookupStatus.invalidPayload,
        ));
        debugPrint('QUOTE PRE-MATCH NON DISPONIBILI');
        return null;
      }

      final matchWinnerMarkets = <BookmakerOdds>[];
      final bestByOutcome = <String, BestOdd>{};
      final bookmakerIds = <int>{};
      var requestedBookmakerSeen = false;

      for (final responseItem in responseData) {
        if (responseItem is! Map<String, dynamic>) {
          continue;
        }

        DateTime? updatedAt;
        final update = responseItem['update']?.toString();

        if (update != null && update.isNotEmpty) {
          updatedAt = DateTime.tryParse(update);
        }

        final bookmakers = responseItem['bookmakers'];

        if (bookmakers is! List) {
          continue;
        }

        for (final bookmakerItem in bookmakers) {
          if (bookmakerItem is! Map<String, dynamic>) {
            continue;
          }

          final bookmakerId = _toInt(bookmakerItem['id']);
          final bookmakerName =
              bookmakerItem['name']?.toString().trim().isNotEmpty == true
              ? bookmakerItem['name'].toString().trim()
              : 'Bookmaker $bookmakerId';

          if (italianBookmakerOnly &&
              !ItalianBookmakerMarketFilter.appearsInItalianMarket(
                bookmakerName,
              )) {
            continue;
          }

          if (normalizedBookmaker != null) {
            if (!_bookmakerMatches(bookmakerName, requestedBookmaker!)) {
              continue;
            }
            requestedBookmakerSeen = true;
          }

          if (bookmakerId > 0) {
            bookmakerIds.add(bookmakerId);
          }

          final bets = bookmakerItem['bets'];

          if (bets is! List) {
            continue;
          }

          for (final betItem in bets) {
            if (betItem is! Map<String, dynamic>) {
              continue;
            }

            final betName = betItem['name']?.toString().trim() ?? '';
            final betId = _toInt(betItem['id']);
            final values = betItem['values'];

            if (values is! List) {
              continue;
            }

            // P19H: DNB e handicap asiatici FULL-TIME con quota reale.
            // Nessuna derivazione delle quote da altri mercati.
            for (final valueItem in values) {
              if (valueItem is! Map<String, dynamic>) continue;
              final outcome = SmartBetRefundableMarketsOddsParser.outcomeFor(
                betName: betName,
                value: valueItem['value']?.toString() ?? '',
              );
              if (outcome == null) continue;
              final odd = _toDouble(valueItem['odd']);
              if (!odd.isFinite || odd <= 1) continue;
              _setBest(
                bestByOutcome,
                outcome: outcome,
                odd: odd,
                bookmakerId: bookmakerId,
                bookmakerName: bookmakerName,
              );
            }

            // Mercati Multigol solo se il feed li quota esplicitamente.
            // Nessuna quota stimata o derivata da Over/Under.
            for (final valueItem in values) {
              if (valueItem is! Map<String, dynamic>) continue;
              final outcome = SmartBetExtraMarketsOddsParser.outcomeFor(
                betName: betName,
                value: valueItem['value']?.toString() ?? '',
              );
              if (outcome == null) continue;
              final odd = _toDouble(valueItem['odd']);
              if (!odd.isFinite || odd <= 1) continue;
              _setBest(
                bestByOutcome,
                outcome: outcome,
                odd: odd,
                bookmakerId: bookmakerId,
                bookmakerName: bookmakerName,
              );
            }

            // B78: only explicit provider quote lines for extra markets.
            // No xG-to-odds conversion and no substitution of FT odds.
            for (final valueItem in values) {
              if (valueItem is! Map<String, dynamic>) continue;
              final outcome = GoalVdLineExtraMarketsOddsParser.outcomeFor(
                betName: betName,
                value: valueItem['value']?.toString() ?? '',
              );
              if (outcome == null) continue;
              final odd = _toDouble(valueItem['odd']);
              if (!odd.isFinite || odd <= 1) continue;
              _setBest(
                bestByOutcome,
                outcome: outcome,
                odd: odd,
                bookmakerId: bookmakerId,
                bookmakerName: bookmakerName,
              );
            }

            // ------------------------------------------------------
            // MATCH WINNER 1X2
            // ------------------------------------------------------
            if (_isMatchWinnerBet(betId, betName)) {
              double homeOdd = 0;
              double drawOdd = 0;
              double awayOdd = 0;

              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final label =
                    valueItem['value']?.toString().trim().toLowerCase() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                if (label == 'home' || label == '1') {
                  homeOdd = odd;
                  _setBest(
                    bestByOutcome,
                    outcome: '1',
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                } else if (label == 'draw' || label == 'x') {
                  drawOdd = odd;
                  _setBest(
                    bestByOutcome,
                    outcome: 'X',
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                } else if (label == 'away' || label == '2') {
                  awayOdd = odd;
                  _setBest(
                    bestByOutcome,
                    outcome: '2',
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                }
              }

              final market = BookmakerOdds(
                fixtureId: fixtureId,
                bookmakerId: bookmakerId,
                bookmakerName: bookmakerName,
                homeOdd: homeOdd,
                drawOdd: drawOdd,
                awayOdd: awayOdd,
                updatedAt: updatedAt,
              );

              if (market.isComplete) {
                matchWinnerMarkets.add(market);
              }

              continue;
            }

            // ------------------------------------------------------
            // DOUBLE CHANCE
            // ------------------------------------------------------
            // HANDICAP EUROPEO FULL-TIME — API ID 9.
            if (betId == 9) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (!odd.isFinite || odd <= 1) {
                  continue;
                }

                final outcome = SmartBetEuropeanHandicapOddsParser.outcomeFor(
                  betId: betId,
                  value: raw,
                );

                if (outcome == null) {
                  continue;
                }

                _setBest(
                  bestByOutcome,
                  outcome: outcome,
                  odd: odd,
                  bookmakerId: bookmakerId,
                  bookmakerName: bookmakerName,
                );
              }

              continue;
            }

            if (_isDoubleChanceBet(betId, betName)) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                final outcome = _doubleChanceOutcome(raw);

                if (outcome == null) {
                  continue;
                }

                _setBest(
                  bestByOutcome,
                  outcome: outcome,
                  odd: odd,
                  bookmakerId: bookmakerId,
                  bookmakerName: bookmakerName,
                );
              }

              continue;
            }

            // ------------------------------------------------------
            // OVER / UNDER GOALS
            // ------------------------------------------------------
            if (_isGoalsOverUnderBet(betId, betName)) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                final outcome = _goalsOutcome(raw);

                if (outcome == null) {
                  continue;
                }

                if (outcome == 'OVER 1.5' ||
                    outcome == 'UNDER 1.5' ||
                    outcome == 'OVER 2.5' ||
                    outcome == 'UNDER 2.5' ||
                    outcome == 'OVER 3.5' ||
                    outcome == 'UNDER 3.5' ||
                    outcome == 'OVER 4.5' ||
                    outcome == 'UNDER 4.5') {
                  _setBest(
                    bestByOutcome,
                    outcome: outcome,
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                }
              }

              continue;
            }

            // ------------------------------------------------------
            // ------------------------------------------------------
            // PATCH 02F-E — MERCATI VERIFICATI SUL FEED REALE
            //
            // 43 = Home Team Score a Goal      -> Yes
            // 44 = Away Team Score a Goal      -> Yes
            // 16 = Total - Home                -> Over 0.5 (fallback)
            // 17 = Total - Away                -> Over 0.5 (fallback)
            // 49 = Total Goals/Both Teams To Score
            //      o/yes 2.5 -> GOAL + O2.5
            //      u/no  2.5 -> NO GOAL + U2.5
            //
            // Multigol 186/223 e combo 183/282 risultano presenti
            // nel catalogo API-Football ma non quotati nelle fixture
            // testate: non vengono esposti finché il feed non li offre.
            // ------------------------------------------------------

            // 14 = Team To Score First
            if (betId == 14) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) continue;

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);
                if (odd <= 1) continue;

                final value = _normalizeText(
                  raw,
                ).replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');

                String? outcome;
                if (value == 'home' || value == '1' || value == 'hometeam') {
                  outcome = 'CASA SEGNA PRIMA';
                } else if (value == 'away' ||
                    value == '2' ||
                    value == 'awayteam') {
                  outcome = 'OSPITE SEGNA PRIMA';
                }

                if (outcome != null) {
                  _setBest(
                    bestByOutcome,
                    outcome: outcome,
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                }
              }
              continue;
            }

            if (betId == 43 || betId == 44) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                final value = _normalizeText(raw);

                if (value == 'yes') {
                  _setBest(
                    bestByOutcome,
                    outcome: betId == 43 ? 'CASA SEGNA' : 'OSPITE SEGNA',
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                }
              }

              continue;
            }

            if (betId == 16 || betId == 17) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                final value = _normalizeText(raw);
                final number = RegExp(
                  r'([0-9]+(?:\.[0-9]+)?)',
                ).firstMatch(value);

                if (value.contains('over')) {
                  final line = number?.group(1);
                  String? outcome;

                  if (line == '0.5') {
                    outcome = betId == 16 ? 'CASA SEGNA' : 'OSPITE SEGNA';
                  } else if (line == '1.5') {
                    outcome = betId == 16 ? 'CASA 2+ GOL' : 'OSPITE 2+ GOL';
                  } else if (line == '2.5') {
                    outcome = betId == 16 ? 'CASA 3+ GOL' : 'OSPITE 3+ GOL';
                  }

                  if (outcome != null) {
                    _setBest(
                      bestByOutcome,
                      outcome: outcome,
                      odd: odd,
                      bookmakerId: bookmakerId,
                      bookmakerName: bookmakerName,
                    );
                  }
                }
              }

              continue;
            }

            // Mercati dedicati team goals.
            if (betId == 234 || betId == 235 || betId == 236 || betId == 237) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) continue;

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);
                if (odd <= 1) continue;

                if (_normalizeText(raw) != 'yes') continue;

                final outcome = switch (betId) {
                  234 => 'CASA 3+ GOL',
                  235 => 'OSPITE 3+ GOL',
                  236 => 'OSPITE 2+ GOL',
                  237 => 'CASA 2+ GOL',
                  _ => '',
                };

                if (outcome.isNotEmpty) {
                  _setBest(
                    bestByOutcome,
                    outcome: outcome,
                    odd: odd,
                    bookmakerId: bookmakerId,
                    bookmakerName: bookmakerName,
                  );
                }
              }
              continue;
            }

            if (betId == 49) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                final outcome = _verifiedGoalTotalComboOutcome(raw);

                if (outcome == null) {
                  continue;
                }

                _setBest(
                  bestByOutcome,
                  outcome: outcome,
                  odd: odd,
                  bookmakerId: bookmakerId,
                  bookmakerName: bookmakerName,
                );
              }

              continue;
            }

            // ------------------------------------------------------
            // BOTH TEAMS TO SCORE
            // ------------------------------------------------------
            if (_isBothTeamsScoreBet(betId, betName)) {
              for (final valueItem in values) {
                if (valueItem is! Map<String, dynamic>) {
                  continue;
                }

                final raw = valueItem['value']?.toString() ?? '';
                final odd = _toDouble(valueItem['odd']);

                if (odd <= 1) {
                  continue;
                }

                final outcome = _bothTeamsOutcome(raw);

                if (outcome == null) {
                  continue;
                }

                _setBest(
                  bestByOutcome,
                  outcome: outcome,
                  odd: odd,
                  bookmakerId: bookmakerId,
                  bookmakerName: bookmakerName,
                );
              }
            }
          }
        }
      }

      if (normalizedBookmaker != null && !requestedBookmakerSeen) {
        _setDiagnostic(cacheKey, const OddsLookupDiagnostic(
          status: OddsLookupStatus.noBookmakers,
        ));
        debugPrint(
          'BOOKMAKER NON DISPONIBILE PER FIXTURE $fixtureId: $requestedBookmaker',
        );
        _marketCache[cacheKey] = null;
        _marketCacheTime[cacheKey] = _now();
        return null;
      }

      MatchOdds? matchWinner;

      if (matchWinnerMarkets.isNotEmpty) {
        final uniqueMarkets = <int, BookmakerOdds>{};

        for (final market in matchWinnerMarkets) {
          final existing = uniqueMarkets[market.bookmakerId];

          if (existing == null) {
            uniqueMarkets[market.bookmakerId] = market;
            continue;
          }

          final currentUpdate = market.updatedAt;
          final oldUpdate = existing.updatedAt;

          if (currentUpdate != null &&
              (oldUpdate == null || currentUpdate.isAfter(oldUpdate))) {
            uniqueMarkets[market.bookmakerId] = market;
          }
        }

        final finalMarkets = uniqueMarkets.values.toList()
          ..sort((a, b) => a.overround.compareTo(b.overround));

        final referenceMarket = finalMarkets.first;

        final bestHome = bestByOutcome['1'];
        final bestDraw = bestByOutcome['X'];
        final bestAway = bestByOutcome['2'];

        if (bestHome != null && bestDraw != null && bestAway != null) {
          matchWinner = MatchOdds(
            fixtureId: fixtureId,
            referenceMarket: referenceMarket,
            singleBookMarkets: List.unmodifiable(finalMarkets),
            bestHome: bestHome,
            bestDraw: bestDraw,
            bestAway: bestAway,
            bookmakerCount: finalMarkets.length,
          );
        }
      }

      final intermarketDiagnostics=IntermarketFeedDiagnostics();
      final intermarketSnapshots=const IntermarketFeedParser().parse(
        rows:responseData,fixtureId:fixtureId,now:_now(),diagnostics:intermarketDiagnostics,
        allowsBookmaker:(name)=>(!italianBookmakerOnly||ItalianBookmakerMarketFilter.appearsInItalianMarket(name))&&
          (normalizedBookmaker==null||_bookmakerMatches(name,requestedBookmaker!)));
      final result = FixtureMarketOdds(
        fixtureId: fixtureId,
        matchWinner: matchWinner,
        bestByOutcome: Map.unmodifiable(bestByOutcome),
        bookmakerCount: bookmakerIds.length,
        intermarketSnapshots:intermarketSnapshots,
        intermarketDiagnostic:intermarketDiagnostics.summary,
        extraQuoteEvidence: GoalVdLineExtraQuoteEvidence.parse(
          rows: responseData, fixtureId: fixtureId, now: _now(),
          allowsBookmaker: (name) =>
              (!italianBookmakerOnly ||
                  ItalianBookmakerMarketFilter.appearsInItalianMarket(name)) &&
              (normalizedBookmaker == null || _bookmakerMatches(name, requestedBookmaker!)),
        ),
      );

      debugPrint('');
      debugPrint('========================================');
      debugPrint('SMARTBET - QUOTE MULTI-MERCATO');
      debugPrint('========================================');

      for (final key in [
        '1',
        'X',
        '2',
        '1X',
        'X2',
        '12',
        'OVER 1.5',
        'UNDER 1.5',
        'OVER 2.5',
        'UNDER 2.5',
        'GOAL',
        'NO GOAL',
      ]) {
        final odd = result.oddFor(key);

        if (odd != null) {
          debugPrint(
            '$key: ${odd.odd.toStringAsFixed(2)} - ${odd.bookmakerName}',
          );
        }
      }

      debugPrint('========================================');

      _setDiagnostic(cacheKey, OddsLookupDiagnostic(
        status: bestByOutcome.isNotEmpty
            ? OddsLookupStatus.available
            : bookmakerIds.isEmpty
                ? italianBookmakerOnly
                    ? OddsLookupStatus.noItalianBookmakers
                    : OddsLookupStatus.noBookmakers
                : OddsLookupStatus.unsupportedMarkets,
        bookmakerCount: bookmakerIds.length,
        recognizedMarketCount: bestByOutcome.length,
      ));
      _marketCache[cacheKey] = result;
      _marketCacheTime[cacheKey] = _now();
      return result;
    } on FormatException {
      _setDiagnostic(cacheKey, const OddsLookupDiagnostic(
        status: OddsLookupStatus.invalidPayload,
      ));
      debugPrint('SMARTBET ODDS INVALID JSON for fixture $fixtureId');
      return null;
    } catch (e) {
      _setDiagnostic(cacheKey, const OddsLookupDiagnostic(
        status: OddsLookupStatus.networkError,
      ));
      // Avoid printing raw error bodies or arbitrary network/URI secrets.
      debugPrint('SMARTBET ODDS NETWORK ERROR for fixture $fixtureId');
      return null;
    }
  }

  // ============================================================
  // HELPERS MERCATI
  // ============================================================

  void _setBest(
    Map<String, BestOdd> map, {
    required String outcome,
    required double odd,
    required int bookmakerId,
    required String bookmakerName,
  }) {
    final key = _normalizeOutcome(outcome);
    final existing = map[key];

    if (existing == null || odd > existing.odd) {
      map[key] = BestOdd(
        outcome: key,
        odd: odd,
        bookmakerId: bookmakerId,
        bookmakerName: bookmakerName,
      );
    }
  }

  bool _isMatchWinnerBet(int betId, String betName) {
    // API-Football pre-match: Bet ID 1 = Match Winner.
    // Il fallback sul nome serve solo per compatibilita se l'id non arriva.
    if (betId > 0) {
      return betId == 1;
    }

    final normalized = _normalizeText(betName);
    return normalized == 'match winner';
  }

  bool _isDoubleChanceBet(int betId, String betName) {
    // API-Football pre-match: Bet ID 12 = Double Chance.
    if (betId > 0) {
      return betId == 12;
    }

    return _normalizeText(betName) == 'double chance';
  }

  bool _isGoalsOverUnderBet(int betId, String betName) {
    // API-Football pre-match:
    // 5  = Goals Over/Under FULL TIME
    // 6  = Goals Over/Under First Half
    // 26 = Goals Over/Under Second Half
    // Usiamo quindi l'ID 5 per evitare qualunque sotto-mercato.
    if (betId > 0) {
      return betId == 5;
    }

    return _normalizeText(betName.replaceAll('/', ' ')) == 'goals over under';
  }

  bool _isBothTeamsScoreBet(int betId, String betName) {
    // API-Football pre-match: Bet ID 8 = Both Teams Score.
    if (betId > 0) {
      return betId == 8;
    }

    final normalized = _normalizeText(betName);
    return normalized == 'both teams score' ||
        normalized == 'both teams to score';
  }

  String? _doubleChanceOutcome(String raw) {
    final value = _normalizeText(
      raw,
    ).replaceAll(' ', '').replaceAll('/', '').replaceAll('-', '');

    if (value == '1x' ||
        value == 'homedraw' ||
        value == 'drawhome' ||
        value == 'homeordraw') {
      return '1X';
    }

    if (value == 'x2' ||
        value == 'drawaway' ||
        value == 'awaydraw' ||
        value == 'draworaway') {
      return 'X2';
    }

    if (value == '12' ||
        value == 'homeaway' ||
        value == 'awayhome' ||
        value == 'homeoraway') {
      return '12';
    }

    return null;
  }

  static final _goalLine = RegExp(
    r'^(over|under)\s*([1-4])[.,]50*$',
    caseSensitive: false,
  );

  String? _goalsOutcome(String raw) {
    final match = _goalLine.firstMatch(raw.trim());
    if (match == null) return null;
    return '${match[1]!.toUpperCase()} ${match[2]}.5';
  }

  static final _goalOverCombo = RegExp(
    r'^(?:o/yes|over/yes|yes/over)2[.,]50*$',
  );
  static final _noGoalUnderCombo = RegExp(
    r'^(?:u/no|under/no|no/under)2[.,]50*$',
  );

  String? _verifiedGoalTotalComboOutcome(String raw) {
    final value = raw.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (_goalOverCombo.hasMatch(value)) return 'GOAL + O2.5';
    if (_noGoalUnderCombo.hasMatch(value)) return 'NO GOAL + U2.5';
    return null;
  }

  String? _bothTeamsOutcome(String raw) {
    final value = _normalizeText(raw);

    if (value == 'yes' ||
        value == 'si' ||
        value == 'goal' ||
        value == 'both teams score yes') {
      return 'GOAL';
    }

    if (value == 'no' || value == 'no goal' || value == 'both teams score no') {
      return 'NO GOAL';
    }

    return null;
  }

  String _normalizeBookmaker(String value) {
    return value.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]+'), '');
  }

  bool _bookmakerMatches(String actual, String wanted) {
    final a = _normalizeBookmaker(actual);
    final w = _normalizeBookmaker(wanted);

    if (a.isEmpty || w.isEmpty) return false;
    // Never accept another bookmaker while the app explicitly asks for Sisal.
    if (w == 'sisal') return a == 'sisal' || a == 'sisalit';
    return a == w || a.contains(w) || w.contains(a);
  }

  String _normalizeText(String value) {
    return value
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  String _normalizeOutcome(String value) {
    return value.trim().toUpperCase();
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _toDouble(dynamic value) {
    final parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString().trim().replaceAll(',', '.') ?? '');
    return parsed != null && parsed.isFinite ? parsed : 0.0;
  }

  static void clearCache() {
    _marketCache.clear();
    _marketCacheTime.clear();
    _marketCacheDiagnostics.clear();
    _providerCooldownUntil = null;
  }

  void dispose() {
    _client.close();
  }
}
