import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/settings_store.dart';
import '../widgets/add_to_personal_coupon_button.dart';
import '../widgets/goalvdline_market_opportunity_panel.dart';
import '../widgets/goalvdline_extra_markets_panel.dart';
import '../widgets/goalvdline_quote_lab_link.dart';
import '../services/goalvdline_extra_markets_service.dart';
import '../services/goalvdline_extra_goal_catalog.dart';
import '../services/goalvdline_extra_market_groups.dart';
import '../services/goalvdline_extra_observation_store.dart';
import '../services/goalvdline_event_study_store.dart';
import '../services/goalvdline_event_forecast_service.dart';
import '../services/goalvdline_verified_goal_timeline.dart';
import 'goalvdline_event_study_screen.dart';
import '../services/goalvdline_half_time_research.dart';
import '../services/goalvdline_team_half_research.dart';
import '../services/api_rate_limiter.dart';
import 'goalvdline_extra_history_screen.dart';
import '../services/goalvdline_market_opportunity_service.dart';
import 'package:share_plus/share_plus.dart';

import '../ai/smartcore.dart';
import '../models/analysis_result.dart';
import '../models/match_model.dart';
import '../services/goalvdline_prematch_eligibility.dart';
import '../repositories/match_repository.dart';
import '../services/odds_service.dart';
import '../services/goalvdline_quote_policy.dart';
import '../services/goalvdline_coupon_risk_service.dart';
import '../widgets/goalvdline_coupon_risk_notice.dart';
import '../services/smartbet_market_probability_service.dart';
import '../services/smartbet_high_handicap_alternative_service.dart';
import '../services/smartbet_multi_market_selection_service.dart';
import '../services/smartbet_shared_local_learning_service.dart';
import '../services/smartbet_refundable_market_candidate_service.dart';
import '../services/football_competition_catalog_service.dart';
import '../services/italian_bookmaker_market_filter.dart';
import '../services/italy_schedule_filter.dart';
import '../services/goalvdline_combinations_fixture_policy.dart';
import '../services/smartbet_ai_service.dart';
import '../services/smartbet_analysis_cache.dart';
import '../services/smartbet_local_auditor.dart';
import '../services/smartbet_reliability_service.dart';
import '../services/goalvdline_market_probability_filter.dart';
import '../services/dual_engine_analysis_service.dart';
import '../services/smartbet_analysis_registration_service.dart';
import '../services/smartbet_x_premium_service.dart';
import '../services/smartbet_multimarket_ranking_service.dart';
import '../services/smartbet_analysis_history_store.dart';
import '../services/smartbet_league_market_reliability_service.dart';
import '../services/smartbet_auto_fixture_selection_service.dart';
import '../widgets/dual_engine_summary.dart';
import '../widgets/goalvdline_three_brains_expansion.dart';
import '../widgets/team_stats_expansion.dart';
import '../widgets/competition_filter_sheet.dart';
import '../services/goalvdline_competition_order.dart';
import '../widgets/goalvdline_competition_groups.dart';
import 'package:smartbet_ai_new/services/smartbet_european_handicap_candidate_service.dart';

enum _CombinationPeriod { today, next2Days, next3Days, custom }

enum _CombinationOutputMode { single, system }

enum _CombinationSystemRisk { prudent, balanced, aggressive }

class CombinationsAiScreen extends StatefulWidget {
  const CombinationsAiScreen({super.key});

  @override
  State<CombinationsAiScreen> createState() => _CombinationsAiScreenState();
}

class _SpecialMarketObservation {
  final MatchModel match;
  final List<GoalVdLineExtraMarketEstimate> estimates;
  final bool comparesAll;
  final List<GoalVdLineExtraMarketEstimate> shadowEstimates;
  final List<GoalVdLineExtraMarketEstimate> teamEstimates;

  const _SpecialMarketObservation({
    required this.match,
    required this.estimates,
    required this.comparesAll,
    this.shadowEstimates = const [],
    this.teamEstimates = const [],
  });

  GoalVdLineExtraMarketEstimate get leading => estimates.first;
  double? get probabilityPercent => leading.probabilityPercent;
}

class _ComboChance {
  final String label;
  final int probability;

  const _ComboChance({required this.label, required this.probability});
}

class _FamilyOptionDetail {
  final String market;
  final int probability;
  final double? odd;
  final String? bookmaker;

  const _FamilyOptionDetail({
    required this.market,
    required this.probability,
    this.odd,
    this.bookmaker,
  });
}

class _CombinationCandidate {
  final MatchModel match;
  final AnalysisResult analysis;
  final String market;
  final int probability;

  /// La stima non calibrata, conservata per lo storico e per il learning.
  final int? originalProbability;
  final double? odd;
  final String? bookmaker;
  final String auditorStatus;
  final List<_FamilyOptionDetail> familyOptions;
  final DualEngineAnalysis? dualAnalysis;
  final SmartBetHighHandicapAlternative? highHandicapAlternative;

  const _CombinationCandidate({
    required this.match,
    required this.analysis,
    required this.market,
    required this.probability,
    this.originalProbability,
    this.odd,
    this.bookmaker,
    this.auditorStatus = 'NON VERIFICATO',
    this.familyOptions = const [],
    this.dualAnalysis,
    this.highHandicapAlternative,
  });

  int? get reliabilityScore => SmartBetReliabilityService.score(
    analysis: analysis,
    market: market,
    probability: probability,
  );

  _CombinationCandidate withDualAnalysis(DualEngineAnalysis value) {
    return _CombinationCandidate(
      match: match,
      analysis: analysis,
      market: market,
      probability: probability,
      originalProbability: originalProbability,
      odd: odd,
      bookmaker: bookmaker,
      auditorStatus: auditorStatus,
      familyOptions: familyOptions,
      dualAnalysis: value,
      highHandicapAlternative: highHandicapAlternative,
    );
  }
}

class _CombinationSystemShadow {
  final String name;
  final List<_CombinationCandidate> picks;

  const _CombinationSystemShadow({required this.name, required this.picks});
}

class _XPremiumDisplayItem {
  final MatchModel match;
  final SmartBetXPremiumAssessment assessment;

  const _XPremiumDisplayItem({required this.match, required this.assessment});
}

class _MultiMarketDisplayItem {
  final MatchModel match;
  final SmartBetRankedMultiMarketFixture ranking;
  const _MultiMarketDisplayItem({required this.match, required this.ranking});
}

class _CombinationsAiScreenState extends State<CombinationsAiScreen> {
  final SmartBetAiService _aiService = SmartBetAiService();
  final SmartBetAnalysisCache _analysisCache = SmartBetAnalysisCache.instance;
  final DualEngineAnalysisService _dualEngineService =
      DualEngineAnalysisService();

  String _selectedMarket = 'X';
  // P19C — una, due o tre famiglie; Combo Chance resta esclusiva.
  final Set<String> _selectedMarkets = <String>{'X'};
  String? _expandedMarketGroup;
  GoalVdLineExtraMarketFamily? _allExtraMarketFamily;
  String? _allExtraGroupId;
  String? _expandedExtraGroupId;
  bool get _multiMarketMode => _selectedMarkets.length > 1;
  String get _selectedMarketLabel {
    final family = _allExtraMarketFamily;
    if (family != null) {
      final groups = GoalVdLineExtraMarketGroups.groups(family);
      for (final group in groups) {
        if (group.id == _allExtraGroupId) return '${group.title} · TUTTI I MERCATI';
      }
      return '${_allExtraMarketFamilyLabel(family)} · TUTTI I MERCATI';
    }
    return _selectedMarkets.map(_marketDisplayName).join(' + ');
  }
  int _topCount = 5;
  int _minimumSmartScore = 0;
  // P20.5: consigliato 65%; l'opt-out "Qualsiasi" resta esplicito.
  int _minimumMarketProbability =
      GoalVdLineMarketProbabilityFilter.recommendedMinimumPercent;

  // P5A — Sistema GoalVdLine
  _CombinationOutputMode _outputMode = _CombinationOutputMode.single;
  _CombinationSystemRisk _systemRisk = _CombinationSystemRisk.balanced;
  int _systemCombinationCount = 5;

  // P21F: percorso separato, mai attivato automaticamente.
  bool _multiMarketRankingEnabled = false;
  final Set<String> _multiMarketFamilies = <String>{'1X2', 'GOAL', 'OVER'};
  final List<_MultiMarketDisplayItem> _multiMarketResults = [];
  // B65: il ranking statistico compare nella stessa scheda Combinazioni.
  // Cache locale della simulazione, senza chiamate bookmaker aggiuntive.
  final Map<int, SmartBetRankedMultiMarketFixture> _combinationRankingCache = {};
  final SmartBetMultiMarketRankingService _multiMarketRanker =
      const SmartBetMultiMarketRankingService();
  SmartBetLeagueMarketReliabilityReport? _historicalEvidence;
  bool _xPremiumEnabled = false;
  // P21U: l'utente indica soltanto il numero di risultati, mai le fixture.
  // I candidati si caricano esclusivamente dopo AVVIA.
  int _autoAvailableCount = 0;
  int _autoExaminedCount = 0;
  int _autoDeepCount = 0;
  int _autoRejectedNoSimulation = 0;
  // Diagnostica locale della ricerca quote: nessuna chiamata aggiuntiva.
  int _combinationFixtureCount = 0;
  int _combinationSportsCount = 0;
  int _combinationDeepCount = 0;
  int _combinationQuotedCount = 0;
  int _combinationAuditRejected = 0;
  bool _xPremiumChoosing = false;
  final Map<int, MatchModel> _xPremiumSelectedMatches = <int, MatchModel>{};
  final List<_XPremiumDisplayItem> _xPremiumResults = <_XPremiumDisplayItem>[];
  final SmartBetXPremiumService _xPremiumService =
      const SmartBetXPremiumService();

  bool _loading = false;
  // B74: filtro Italia applicato prima dell'analisi sportiva; la verifica
  // della disponibilità sui singoli bookmaker resta obbligatoria alla fine.
  bool _italyScheduleOnly = true;
  final _competitionCatalog = const FootballCompetitionCatalogService();
  Map<String, FootballCompetitionCatalogEntry> _catalogByKey = const {};
  // Stato originale dei filtri, conservato durante l'integrazione B63.
  _CombinationPeriod _period = _CombinationPeriod.today;
  DateTimeRange? _customPeriod;
  final Set<String> _selectedCompetitionKeys = <String>{};
  // B66: fixture future con ID validi nel periodo/nei campionati scelti.
  // E' un conteggio di candidate, non di pronostici già elaborati.
  int? _periodAvailableFixtureCount;
  int? _selectedAvailableFixtureCount;

  // Unico filtro usato da Combinazioni, X Premium, Multimercato e selettore:
  // competizione e periodo sono verificati prima di consumare richieste API.
  List<MatchModel> _eligibleFixtures(
    Iterable<MatchModel> matches, {
    Set<String>? selectedCompetitionKeys,
  }) =>
      GoalVdLineCombinationsFixturePolicy.eligibleMatches(
        matches,
        italianScheduleOnly: _italyScheduleOnly,
        selectedCompetitionKeys:
            selectedCompetitionKeys ?? _selectedCompetitionKeys,
        isUpcoming: _isUpcoming,
      );

  // La verifica marca/mercato resta ESCLUSIVAMENTE finale.
  bool _marketAvailableInItalianFeed(_CombinationCandidate pick) =>
      pick.odd != null && pick.odd!.isFinite && pick.odd! > _minimumOdd &&
      pick.bookmaker != null &&
      ItalyScheduleFilter.allows(pick.match) &&
      ItalianBookmakerMarketFilter.appearsInItalianMarket(pick.bookmaker!);

  bool _checkingOdds = false;
  int _processed = 0;
  int _total = 0;
  int _errors = 0;

  String? _errorMessage;

  final List<_CombinationCandidate> _results = [];
  // Display-only sports forecasts; never used in coupon/share/system output.
  final List<_CombinationCandidate> _sportsOnlyPreview = [];
  // B79: informational scenarios ONLY. Never included in _results,
  // system slips, sharing or official AI accuracy metrics. Personal saves are explicit only.
  final List<_SpecialMarketObservation> _specialMarketObservations = [];
  final List<_SpecialMarketObservation> _observationPageResults = [];
  int _minimumObservationProbability = 0;

  void _applyObservationFilter() {
    _specialMarketObservations
      ..clear()
      ..addAll(_observationPageResults.where((item) {
        final p = item.probabilityPercent;
        return p != null && p.isFinite && p >= _minimumObservationProbability;
      }).take(_topCount));
  }
  bool _extraQuoteLookupRunning = false;
  static const int _observationPageSize = 45;
  int _observationEligible = 0;
  int _observationOffset = 0;
  int _observationNumeric = 0;
  int _observationAnalyzed = 0;
  bool _observationNeedsTimeline = false;
  String? _observationMissingEvidence;
  bool _observationCooldown = false;
  String? _observationScope;
  List<MatchModel> _observationSnapshot = const [];

  String get _currentObservationScope {
    final competitions = _selectedCompetitionKeys.toList()..sort();
    return [
      _period, _customPeriod, _italyScheduleOnly, competitions.join(','),
      _selectedMarkets.join(','), _allExtraMarketFamily, _allExtraGroupId,
      _topCount,
    ].join('|');
  }
  bool get _isSpecialSelected =>
      _allExtraMarketFamily != null ||
      _selectedMarkets.any(GoalVdLineExtraMarketsService.isExtraMarket);

  // P5B — combinazioni coordinate realmente disponibili nella UI.
  final List<_CombinationSystemShadow> _systemResults = [];
  int _selectedSystemIndex = 0;

  final Set<int> _expandedComboFixtures = {};

  static const int _batchSize = 3;
  /// Only the first five read-only forecasts are compared to Diego:
  /// a missing bookmaker quote must not hide the second AI or cause
  /// unbounded external analysis requests.
  Future<void> _enrichUnquotedPreviewWithDiego() async {
    final cap = math.min(5, _sportsOnlyPreview.length);
    for (var i = 0; i < cap; i++) {
      if (!mounted) return;
      final pick = _sportsOnlyPreview[i];
      try {
        final dual = await _dualEngineService.attachDiego(
          match: pick.match,
          smartBet: pick.analysis,
          smartBetMarket: pick.market,
          smartBetProbability: pick.probability,
          smartBetOdd: null,
        );
        if (!mounted) return;
        _sportsOnlyPreview[i] = pick.withDualAnalysis(dual);
      } catch (error) {
        debugPrint('COMBINATIONS UNQUOTED DIEGO: $error');
      }
    }
  }

  bool _acceptsMarketProbability(int probability) =>
      GoalVdLineMarketProbabilityFilter.accepts(
        probability: probability,
        minimumPercent: _minimumMarketProbability,
      );

  static const double _minimumOdd = GoalVdLineQuotePolicy.minimumOdd;

  static const Map<String, GoalVdLineExtraMarketFamily> _extraFamilyGroups = {
    'Risultato 1° tempo': GoalVdLineExtraMarketFamily.firstHalf,
    'Risultato 2° tempo': GoalVdLineExtraMarketFamily.secondHalf,
    'Multigol speciali': GoalVdLineExtraMarketFamily.multigolSpecial,
    'Combo Tempi/Finale': GoalVdLineExtraMarketFamily.comboTempi,
    'Speciali Gol': GoalVdLineExtraMarketFamily.specialGoals,
  };

  String _allExtraMarketFamilyLabel(GoalVdLineExtraMarketFamily family) {
    for (final group in _extraFamilyGroups.entries) {
      if (group.value == family) return group.key;
    }
    return 'Altri';
  }

  // P19I — gruppi di sola presentazione. I valori dei mercati restano
  // invariati per quote, probabilita, Auditor e storico.
  static const Map<String, List<String>> _marketGroups = {
    'Risultato partita': ['1', 'X', '2', '1X', 'X2', '12', 'DRAW NO BET'],
    'Gol e Over/Under': [
      'OVER',
      'UNDER',
      'GOAL',
      'NO GOAL',
      'CASA SEGNA',
      'OSPITE SEGNA',
      'MULTIGOL',
    ],
    'Combinazioni avanzate': ['COMBO AVANZATE', 'MERCATI OPPURE'],
    'Handicap': ['HANDICAP EUROPEO', 'HANDICAP ASIATICO'],
    'Risultato 1° tempo':
        GoalVdLineExtraMarketsService.firstHalfMarkets,
    'Risultato 2° tempo':
        GoalVdLineExtraMarketsService.secondHalfMarkets,
    'Multigol speciali': GoalVdLineExtraGoalCatalog.multigol,
    'Combo Tempi/Finale': GoalVdLineExtraGoalCatalog.comboTempi,
    'Speciali Gol': GoalVdLineExtraGoalCatalog.specialGoals,
  };

  @override
  void dispose() {
    _aiService.dispose();
    _dualEngineService.dispose();
    super.dispose();
  }

  // ============================================================
  // MARKET PROBABILITY
  // ============================================================

  int _probabilityFor(AnalysisResult result, String market) {
    switch (market) {
      case 'DNB CASA':
      case 'DNB OSPITE':
        return SmartBetRefundableMarketCandidateService.drawNoBetProbability(
          result,
          market,
        );
      case '1':
        return result.homeProbability;

      case 'X':
        return result.drawProbability;

      case '2':
        return result.awayProbability;

      case '1X':
        return (result.homeProbability + result.drawProbability).clamp(0, 100);

      case 'X2':
        return (result.drawProbability + result.awayProbability).clamp(0, 100);

      case '12':
        return (result.homeProbability + result.awayProbability).clamp(0, 100);

      case 'OVER 1.5':
        return result.over15Probability;

      case 'UNDER 1.5':
        return result.under15Probability;

      case 'OVER 2.5':
        return result.over25Probability;

      case 'UNDER 2.5':
        return result.under25Probability;

      case 'GOAL':
        return result.goalProbability;

      case 'NO GOAL':
        return result.noGoalProbability;
      default:
        return SmartBetMarketProbabilityService.probabilityFor(result, market);
    }
  }

  List<String> _familyOptions(String market) {
    switch (market) {
      case 'HANDICAP EUROPEO':
      case 'HANDICAP ASIATICO':
        return const <String>[];
      case 'DRAW NO BET':
        return SmartBetRefundableMarketCandidateService.drawNoBet;
      case 'MULTIGOL':
        return const [
          'MULTIGOL 1-4',
          'MULTIGOL 2-4',
          'MULTIGOL 2-5',
          'MULTIGOL 3-5',
        ];
      case 'MERCATI OPPURE':
        return SmartBetMarketProbabilityService.orMarkets;
      case 'COMBO AVANZATE':
        return const [
          '1X + O1.5',
          'X2 + O1.5',
          '1X + U3.5',
          'X2 + U3.5',
          '1 + O1.5',
          '2 + O1.5',
          '1 + U3.5',
          '2 + U3.5',
          '1X + O2.5',
          'X2 + O2.5',
          '1X + U2.5',
          'X2 + U2.5',
          'GOAL + O2.5',
          'NO GOAL + U2.5',
        ];
      case 'OVER':
        return const ['OVER 1.5', 'OVER 2.5', 'OVER 3.5', 'OVER 4.5'];
      case 'UNDER':
        return const ['UNDER 1.5', 'UNDER 2.5', 'UNDER 3.5', 'UNDER 4.5'];
      case 'CASA SEGNA':
        return const [
          'CASA SEGNA',
          'CASA SEGNA PRIMA',
          'CASA 2+ GOL',
          'CASA 3+ GOL',
        ];
      case 'OSPITE SEGNA':
        return const [
          'OSPITE SEGNA',
          'OSPITE SEGNA PRIMA',
          'OSPITE 2+ GOL',
          'OSPITE 3+ GOL',
        ];
      default:
        return [market];
    }
  }

  bool _isFamilyMarket(String market) {
    return market == 'OVER' ||
        market == 'UNDER' ||
        market == 'CASA SEGNA' ||
        market == 'OSPITE SEGNA' ||
        market == 'HANDICAP EUROPEO' ||
        market == 'MULTIGOL' ||
        market == 'COMBO AVANZATE' ||
        market == 'MERCATI OPPURE' ||
        market == 'DRAW NO BET' ||
        market == 'HANDICAP ASIATICO';
  }

  int _searchProbabilityFor(AnalysisResult result, String market) {
    // Solo proxy per la shortlist preliminare.
    // NON rappresenta una probabilita Handicap.
    if (market == 'HANDICAP ASIATICO') {
      return SmartBetRefundableMarketCandidateService.searchProxy(result);
    }
    if (market == 'HANDICAP EUROPEO') {
      return math.max(
        result.homeProbability,
        math.max(result.drawProbability, result.awayProbability),
      );
    }

    if (!_isFamilyMarket(market)) {
      // Mercati normali: identico comportamento precedente.
      return _probabilityFor(result, market);
    }

    var best = 0;

    for (final option in _familyOptions(market)) {
      final probability = _probabilityFor(result, option);

      if (probability > best) {
        best = probability;
      }
    }

    return best;
  }

  _CombinationCandidate? _bestFamilyQuotedCandidate({
    required _CombinationCandidate candidate,
    required dynamic marketOdds,
    required String family,
  }) {
    final handicapCandidates = family == 'HANDICAP EUROPEO'
        ? SmartBetEuropeanHandicapCandidateService.candidates(
            expectedHomeGoals: candidate.analysis.expectedHomeGoals,
            expectedAwayGoals: candidate.analysis.expectedAwayGoals,
            quotedOutcomes: marketOdds?.bestByOutcome.keys ?? const <String>[],
          )
        : const <({String market, int probability})>[];

    final asianCandidates = family == 'HANDICAP ASIATICO'
        ? SmartBetRefundableMarketCandidateService.asianCandidates(
            analysis: candidate.analysis,
            quotedOutcomes: marketOdds?.bestByOutcome.keys ?? const <String>[],
          )
        : const <({String market, int probability})>[];
    final handicapProbabilities = <String, int>{
      for (final item in handicapCandidates) item.market: item.probability,
      for (final item in asianCandidates) item.market: item.probability,
    };

    final Iterable<String> options =
        family == 'HANDICAP EUROPEO' || family == 'HANDICAP ASIATICO'
        ? handicapProbabilities.keys
        : _familyOptions(family);

    final familyOptions = <_FamilyOptionDetail>[];

    String? selectedMarket;
    int selectedProbability = -1;
    double? selectedOdd;
    String? selectedBookmaker;

    for (final option in options) {
      final bestOdd = marketOdds?.oddFor(option);
      final probability =
          family == 'HANDICAP EUROPEO' || family == 'HANDICAP ASIATICO'
          ? (handicapProbabilities[option] ?? 0)
          : _probabilityFor(candidate.analysis, option);

      // Conserviamo SEMPRE la casistica per mostrarla all'utente,
      // anche se non ha quota o la quota è sotto il minimo.
      familyOptions.add(
        _FamilyOptionDetail(
          market: option,
          probability: probability,
          odd: bestOdd?.odd,
          bookmaker: bestOdd?.bookmakerName,
        ),
      );

      // Per la scelta SmartBet restano validi i filtri reali.
      // A quoted long shot is not a recommended alternative to a strong
      // sporting prediction, even when the user disables the display filter.
      if (probability < math.max(65, _minimumMarketProbability) ||
          bestOdd == null || bestOdd.odd <= _minimumOdd) {
        continue;
      }

      if (selectedMarket == null || probability > selectedProbability) {
        selectedMarket = option;
        selectedProbability = probability;
        selectedOdd = bestOdd.odd;
        selectedBookmaker = bestOdd.bookmakerName;
      }
    }

    if (selectedMarket == null || selectedOdd == null) {
      return null;
    }

    return _CombinationCandidate(
      match: candidate.match,
      analysis: candidate.analysis,
      market: selectedMarket,
      probability: selectedProbability,
      odd: selectedOdd,
      bookmaker: selectedBookmaker,
      familyOptions: familyOptions,
      highHandicapAlternative: SmartBetHighHandicapAlternativeService.find(
        primaryMarket: selectedMarket,
        analysis: candidate.analysis,
        odds: marketOdds is FixtureMarketOdds ? marketOdds : null,
        minimumProbability: math.max(65, _minimumMarketProbability),
        minimumOdd: _minimumOdd,
      ),
    );
  }

  int _advancedShortlistSize(int available) {
    // v1.2.1 — la deep analysis deve vedere un pool abbastanza ampio
    // da poter correggere il ranking preliminare di SmartCore.
    //
    // Top 5  -> fino a 20 candidate
    // Top 10 -> fino a 30 candidate
    // Top 15 -> massimo 30 candidate
    final desired = math.min(30, math.max(18, (_topCount * 3) + 5));
    return math.min(available, desired);
  }

  int _combinationSportsCompare(
    _CombinationCandidate a,
    _CombinationCandidate b,
  ) {
    // Combinazioni AI: l'utente ha già scelto il mercato.
    //
    // La probabilità dell'evento richiesto resta quindi il criterio
    // principale. Reliability serve a distinguere candidate con
    // probabilità equivalente, senza far scavalcare una probabilità
    // più alta da una più bassa.
    final probability = b.probability.compareTo(a.probability);
    if (probability != 0) return probability;

    final reliabilityA = a.reliabilityScore;
    final reliabilityB = b.reliabilityScore;

    if (reliabilityA != null && reliabilityB != null) {
      final reliability = reliabilityB.compareTo(reliabilityA);
      if (reliability != 0) return reliability;
    } else {
      if (reliabilityA != null) return -1;
      if (reliabilityB != null) return 1;
    }

    final smartScore = b.analysis.smartScore.compareTo(a.analysis.smartScore);
    if (smartScore != 0) return smartScore;

    return a.match.fixtureId.compareTo(b.match.fixtureId);
  }

  // ============================================================
  // COMBO CHANCE
  // ============================================================

  double _poissonProbability(double lambda, int goals) {
    if (lambda <= 0 || goals < 0) {
      return 0.0;
    }

    var factorial = 1;

    for (var i = 2; i <= goals; i++) {
      factorial *= i;
    }

    return math.pow(lambda, goals).toDouble() * math.exp(-lambda) / factorial;
  }

  List<_ComboChance> _comboChances(AnalysisResult result) {
    final homeLambda = result.expectedHomeGoals;
    final awayLambda = result.expectedAwayGoals;

    if (homeLambda <= 0 || awayLambda <= 0) {
      return const [];
    }

    const maxGoals = 8;

    final scores = <({int home, int away, double probability})>[];

    var totalMass = 0.0;

    for (var home = 0; home <= maxGoals; home++) {
      final homeProbability = _poissonProbability(homeLambda, home);

      for (var away = 0; away <= maxGoals; away++) {
        final awayProbability = _poissonProbability(awayLambda, away);

        final probability = homeProbability * awayProbability;

        totalMass += probability;

        scores.add((home: home, away: away, probability: probability));
      }
    }

    if (totalMass <= 0) {
      return const [];
    }

    int probabilityWhere(bool Function(int home, int away) condition) {
      var probability = 0.0;

      for (final score in scores) {
        if (condition(score.home, score.away)) {
          probability += score.probability;
        }
      }

      return ((probability / totalMass) * 100).round().clamp(0, 100);
    }

    final combos = <_ComboChance>[
      _ComboChance(
        label: '1X + O1.5',
        probability: probabilityWhere(
          (home, away) => home >= away && home + away >= 2,
        ),
      ),
      _ComboChance(
        label: 'X2 + O1.5',
        probability: probabilityWhere(
          (home, away) => away >= home && home + away >= 2,
        ),
      ),
      _ComboChance(
        label: '1 + O1.5',
        probability: probabilityWhere(
          (home, away) => home > away && home + away >= 2,
        ),
      ),
      _ComboChance(
        label: '2 + O1.5',
        probability: probabilityWhere(
          (home, away) => away > home && home + away >= 2,
        ),
      ),
      _ComboChance(
        label: '1X + U3.5',
        probability: probabilityWhere(
          (home, away) => home >= away && home + away <= 3,
        ),
      ),
      _ComboChance(
        label: 'X2 + U3.5',
        probability: probabilityWhere(
          (home, away) => away >= home && home + away <= 3,
        ),
      ),
      _ComboChance(
        label: '1 + GOAL',
        probability: probabilityWhere(
          (home, away) => home > away && home > 0 && away > 0,
        ),
      ),
      _ComboChance(
        label: '2 + GOAL',
        probability: probabilityWhere(
          (home, away) => away > home && home > 0 && away > 0,
        ),
      ),
      _ComboChance(
        label: '1 + NO GOAL',
        probability: probabilityWhere(
          (home, away) => home > away && (home == 0 || away == 0),
        ),
      ),
      _ComboChance(
        label: '2 + NO GOAL',
        probability: probabilityWhere(
          (home, away) => away > home && (home == 0 || away == 0),
        ),
      ),
      _ComboChance(
        label: 'GOAL + O2.5',
        probability: probabilityWhere(
          (home, away) => home > 0 && away > 0 && home + away >= 3,
        ),
      ),
      _ComboChance(
        label: 'NO GOAL + U2.5',
        probability: probabilityWhere(
          (home, away) => (home == 0 || away == 0) && home + away <= 2,
        ),
      ),
    ];

    // Non mostriamo combinazioni statisticamente troppo deboli.
    final reliable = combos.where((combo) => combo.probability >= 30).toList();

    reliable.sort((a, b) => b.probability.compareTo(a.probability));

    return reliable;
  }

  Widget _comboChanceSection(AnalysisResult result, int fixtureId) {
    final combos = _comboChances(result);

    if (combos.isEmpty) {
      return const SizedBox.shrink();
    }

    final expanded = _expandedComboFixtures.contains(fixtureId);
    final showAll = _selectedMarket == 'COMBO CHANCE';

    final visible = showAll
        ? combos
        : (expanded ? combos : combos.take(6).toList());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        Row(
          children: [
            const Icon(Icons.hub_outlined, size: 16, color: Color(0xFF00C853)),
            const SizedBox(width: 6),
            Text(
              showAll ? 'TUTTE LE COMBO' : 'COMBO CHANCE',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.7,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: visible.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 7,
            mainAxisSpacing: 7,
            childAspectRatio: 1.75,
          ),
          itemBuilder: (context, index) {
            final combo = visible[index];

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF00C853).withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    combo.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${combo.probability}%',
                    style: const TextStyle(
                      color: Color(0xFF00C853),
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        if (!showAll && combos.length > 6) ...[
          const SizedBox(height: 5),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                setState(() {
                  if (expanded) {
                    _expandedComboFixtures.remove(fixtureId);
                  } else {
                    _expandedComboFixtures.add(fixtureId);
                  }
                });
              },
              child: Text(
                expanded ? 'MOSTRA MENO' : 'MOSTRA TUTTE',
                style: const TextStyle(
                  color: Color(0xFF00C853),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 2),
        const Text(
          'Probabilità congiunte stimate dal modello '
          'sulla distribuzione dei possibili punteggi.',
          style: TextStyle(color: Colors.white30, fontSize: 9, height: 1.3),
        ),
      ],
    );
  }

  // ============================================================
  // PERIODO PARTITE
  // ============================================================

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  String _shortDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month';
  }

  String get _periodLabel {
    switch (_period) {
      case _CombinationPeriod.today:
        return 'Oggi';

      case _CombinationPeriod.next2Days:
        return '2 giorni';

      case _CombinationPeriod.next3Days:
        return 'Prossimi 3 giorni';

      case _CombinationPeriod.custom:
        final range = _customPeriod;

        if (range == null) {
          return 'Personalizzato';
        }

        return '${_shortDate(range.start)} - '
            '${_shortDate(range.end)}';
    }
  }

  List<DateTime> _selectedDates() {
    final today = _dateOnly(DateTime.now());

    switch (_period) {
      case _CombinationPeriod.today:
        return [today];

      case _CombinationPeriod.next2Days:
        return [today, today.add(const Duration(days: 1))];

      case _CombinationPeriod.next3Days:
        return List<DateTime>.generate(
          3,
          (index) => today.add(Duration(days: index)),
        );

      case _CombinationPeriod.custom:
        final range = _customPeriod;

        if (range == null) {
          return [today];
        }

        final start = _dateOnly(range.start);
        final end = _dateOnly(range.end);

        final days = end.difference(start).inDays + 1;

        return List<DateTime>.generate(
          days,
          (index) => start.add(Duration(days: index)),
        );
    }
  }

  Future<List<MatchModel>> _loadMatchesForSelectedPeriod() async {
    final dates = _selectedDates();
    final today = _dateOnly(DateTime.now());

    final batches = await Future.wait(
      dates.map((date) {
        if (_dateOnly(date) == today) {
          return MatchRepository.getTodayMatches();
        }

        return MatchRepository.getMatchesByDate(date);
      }),
    );

    final unique = <int, MatchModel>{};

    for (final batch in batches) {
      for (final match in batch) {
        unique[match.fixtureId] = match;
      }
    }

    final matches = unique.values.toList();

    matches.sort((a, b) {
      try {
        return DateTime.parse(a.date).compareTo(DateTime.parse(b.date));
      } catch (_) {
        return 0;
      }
    });

    return matches;
  }

  Future<void> _selectCustomPeriod() async {
    final today = _dateOnly(DateTime.now());

    final initialRange =
        _customPeriod ??
        DateTimeRange(start: today, end: today.add(const Duration(days: 2)));

    final selected = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
      initialDateRange: initialRange,
      helpText: 'Periodo combinazioni GoalVdLine',
      saveText: 'CONFERMA',
    );

    if (selected == null || !mounted) {
      return;
    }

    final length =
        _dateOnly(selected.end).difference(_dateOnly(selected.start)).inDays +
        1;

    if (length > 7) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Per ora puoi selezionare '
            'un massimo di 7 giorni.',
          ),
        ),
      );

      return;
    }

    setState(() {
      _period = _CombinationPeriod.custom;
      _customPeriod = selected;

      _selectedCompetitionKeys.clear();
      _periodAvailableFixtureCount = null;
      _selectedAvailableFixtureCount = null;
      _expandedComboFixtures.clear();
      _results.clear();
      _xPremiumSelectedMatches.clear();
      _xPremiumResults.clear();
      _multiMarketResults.clear();

      _errorMessage = null;
      _processed = 0;
      _total = 0;
      _errors = 0;
    });
  }

  // ============================================================
  // PARTITA NON INIZIATA
  // ============================================================

  bool _isUpcoming(MatchModel match) =>
      GoalVdLinePrematchEligibility.allows(match);

  String get _systemRiskName {
    switch (_systemRisk) {
      case _CombinationSystemRisk.prudent:
        return 'PRUDENTE';
      case _CombinationSystemRisk.balanced:
        return 'EQUILIBRATO';
      case _CombinationSystemRisk.aggressive:
        return 'AGGRESSIVO';
    }
  }

  double get _systemCoreRatio {
    switch (_systemRisk) {
      case _CombinationSystemRisk.prudent:
        return 0.60;
      case _CombinationSystemRisk.balanced:
        return 0.40;
      case _CombinationSystemRisk.aggressive:
        return 0.20;
    }
  }

  String _systemCandidateKey(_CombinationCandidate item) {
    return '${item.match.fixtureId}|'
        '${item.market.trim().toUpperCase()}';
  }

  int _systemReliability(_CombinationCandidate item) {
    return item.reliabilityScore ??
        ((item.probability * 0.60) + (item.analysis.smartScore * 0.40)).round();
  }

  int _systemCandidateCompare(
    _CombinationCandidate a,
    _CombinationCandidate b,
  ) {
    final reliability = _systemReliability(b).compareTo(_systemReliability(a));

    if (reliability != 0) return reliability;

    final probability = b.probability.compareTo(a.probability);
    if (probability != 0) return probability;

    return b.analysis.smartScore.compareTo(a.analysis.smartScore);
  }

  List<_CombinationSystemShadow> _buildCombinationSystemShadow(
    List<_CombinationCandidate> source,
  ) {
    if (source.isEmpty) {
      return const <_CombinationSystemShadow>[];
    }

    final ranked = List<_CombinationCandidate>.of(source)
      ..sort(_systemCandidateCompare);

    // P5B.1 — non ridurre silenziosamente la dimensione richiesta.
    //
    // Se l'utente chiede, ad esempio, 5 eventi per combinazione
    // ma ne esistono solo 4 realmente validi, il sistema non viene
    // creato. Non aggiungiamo selezioni deboli e non produciamo
    // una combinazione più corta di quella richiesta.
    if (ranked.length < _topCount) {
      debugPrint(
        'SISTEMA INSUFFICIENTE | '
        'richiesti $_topCount | '
        'validi ${ranked.length}',
      );

      return const <_CombinationSystemShadow>[];
    }

    final targetSize = _topCount;

    final sharedCoreCount = math.min(
      targetSize,
      math.max(1, (targetSize * _systemCoreRatio).ceil()),
    );

    final core = ranked.take(sharedCoreCount).toList();
    final alternatives = ranked.skip(sharedCoreCount).toList();

    final variableSlots = targetSize - core.length;
    final raw = <_CombinationSystemShadow>[];

    for (var index = 0; index < _systemCombinationCount; index++) {
      final picks = <_CombinationCandidate>[...core];

      if (variableSlots > 0 && alternatives.isNotEmpty) {
        for (var slot = 0; slot < variableSlots; slot++) {
          final alternativeIndex = (index + slot) % alternatives.length;

          final candidate = alternatives[alternativeIndex];

          if (!picks.any(
            (item) => item.match.fixtureId == candidate.match.fixtureId,
          )) {
            picks.add(candidate);
          }
        }

        // Se una rotazione incontra duplicati fixture,
        // completa con le migliori alternative rimaste.
        if (picks.length < targetSize) {
          for (final candidate in alternatives) {
            if (picks.length >= targetSize) break;

            if (!picks.any(
              (item) => item.match.fixtureId == candidate.match.fixtureId,
            )) {
              picks.add(candidate);
            }
          }
        }
      }

      raw.add(
        _CombinationSystemShadow(
          name: 'COMBINAZIONE ${index + 1}',
          picks: picks,
        ),
      );
    }

    // Mai mostrare due sistemi identici.
    String keyFor(_CombinationSystemShadow coupon) {
      final parts =
          coupon.picks
              .map((item) => '${item.match.fixtureId}|${item.market}')
              .toList()
            ..sort();

      return parts.join('||');
    }

    final seen = <String>{};
    final unique = <_CombinationSystemShadow>[];

    for (final coupon in raw) {
      final key = keyFor(coupon);

      if (seen.add(key)) {
        unique.add(coupon);
      }
    }

    debugPrint('');
    debugPrint('========================================');
    debugPrint('COMBINAZIONI GOALVDLINE — SISTEMA P5A');
    debugPrint('========================================');
    debugPrint(
      'Mercato: $_selectedMarketLabel | '
      'Profilo: $_systemRiskName | '
      'Eventi: $targetSize | '
      'CORE: $sharedCoreCount | '
      'Pool: ${ranked.length}',
    );
    debugPrint(
      'Richieste: $_systemCombinationCount | '
      'Uniche: ${unique.length}',
    );

    for (final coupon in unique) {
      debugPrint('');
      debugPrint('${coupon.name} | ${coupon.picks.length}/$targetSize');

      for (var i = 0; i < coupon.picks.length; i++) {
        final item = coupon.picks[i];

        debugPrint(
          '${i + 1}. '
          '${item.match.homeTeam} - ${item.match.awayTeam} | '
          '${item.market} | '
          'P ${item.probability} | '
          'REL ${_systemReliability(item)} | '
          'SCORE ${item.analysis.smartScore}',
        );
      }
    }

    if (unique.length > 1) {
      debugPrint('');
      debugPrint('--- OVERLAP ---');

      for (var i = 0; i < unique.length; i++) {
        final a = unique[i];

        final aKeys = a.picks
            .map((e) => '${e.match.fixtureId}|${e.market}')
            .toSet();

        for (var j = i + 1; j < unique.length; j++) {
          final b = unique[j];

          final overlap = b.picks
              .where((e) => aKeys.contains('${e.match.fixtureId}|${e.market}'))
              .length;

          debugPrint(
            '${a.name} ↔ ${b.name}: '
            '$overlap/$targetSize',
          );
        }
      }
    }

    debugPrint('========================================');
    debugPrint('');

    return unique;
  }

  // ============================================================
  // P21U — X PREMIUM (numero richiesto e selezione automatica)
  // ============================================================

  /// P21U — Preselezione automatica, senza quote e senza pop-up di fixture.
  /// Il filtro del palinsesto e quello dei campionati rimangono dell'utente.
  /// Esegue le valutazioni solo dopo il tap sul pulsante AVVIA.
  Future<List<MatchModel>> _automaticCandidatePool({
    required bool drawOnly,
  }) async {
    final fixtures = _eligibleFixtures(
      await _loadMatchesForSelectedPeriod(),
    );
    _autoAvailableCount = fixtures.length;
    _autoExaminedCount = 0;
    _autoDeepCount = 0;
    _autoRejectedNoSimulation = 0;
    if (fixtures.isEmpty) return const <MatchModel>[];

    // P21U/B52: il primo gruppo cronologico (spesso Serie C e Serie D)
    // non deve esaurire il budget prima di arrivare alle altre competizioni.
    // Round-robin per campionato, data conservata dentro ciascun gruppo.
    const initialBudget = 45;
    const maxPreliminary = 75;
    const maxDeep = 30;
    final selector = const SmartBetAutoFixtureSelectionService();
    final preliminaryFixtures = selector.diversifiedPreliminary<MatchModel>(
      candidates: fixtures,
      competitionKeyOf: CompetitionFilterSheet.keyFor,
      limit: math.min(maxPreliminary, fixtures.length),
    );
    final preliminary = <SmartBetAutomaticFixtureEstimate>[];
    final preliminaryDraws = <int, SmartBetXPremiumAssessment>{};
    final byId = <int, MatchModel>{};
    final desiredDeep = math.min(30, math.max(12, _topCount * 2));
    for (
      var start = 0;
      start < preliminaryFixtures.length;
      start += _batchSize
    ) {
      // Si espande solo se le prime 45 fixture non contengono un numero
      // adeguato di candidate realmente simulabili. Mai oltre 75 preliminari.
      if (start >= initialBudget && preliminary.length >= desiredDeep) break;
      final end = math.min(start + _batchSize, preliminaryFixtures.length);
      final batch = preliminaryFixtures.sublist(start, end);
      final estimates = await Future.wait(
        batch.map((match) async {
          try {
            var base = await _analysisCache.read(match.fixtureId);
            // Una cache storica priva di xG non deve bloccare per sempre
            // una partita: la pre-analisi tenta dati aggiornati una volta.
            if (base == null ||
                !SmartBetMultiMarketRankingService.hasSimulationInputs(base)) {
              base = await SmartCore.analyze(match);
            }
            // Entrambe le ricerche X Premium e Multimercato usano un
            // simulatore con xG: non selezionare fixture che ne sono prive.
            if (!SmartBetMultiMarketRankingService.hasSimulationInputs(base)) {
              return null;
            }
            final quality = base.dataConfidence > 0 &&
                    base.dataConfidence <= 100
                ? base.dataConfidence / 100.0
                : null;
            double? probability;
            if (drawOnly) {
              // Screen with the same simulated draw and priority rule as
              // the final list. Local 1X2 buckets used to break ties by ID.
              final estimate = _xPremiumService.assess(
                fixtureId: match.fixtureId,
                analysis: base,
              );
              probability = estimate.simulatedDraw;
              preliminaryDraws[match.fixtureId] = estimate;
            } else {
              final ranked = _multiMarketRanker.rank(
                selectedMatches: [
                  SmartBetMultiMarketFixture(
                    fixtureId: match.fixtureId,
                    analysis: base,
                  ),
                ],
                families: _multiMarketFamilies.toList(growable: false),
              );
              probability = ranked.single.selection?.probability;
            }
            if (probability == null || !probability.isFinite ||
                probability <= 0 || probability > 1) {
              return null;
            }
            return SmartBetAutomaticFixtureEstimate(
              fixtureId: match.fixtureId,
              probability: probability,
              dataQuality: quality,
            );
          } catch (error) {
            debugPrint('P21U preliminare ${match.fixtureId}: $error');
            return null;
          }
        }),
      );
      for (var index = 0; index < batch.length; index++) {
        final estimate = estimates[index];
        if (estimate == null) continue;
        preliminary.add(estimate);
        byId[batch[index].fixtureId] = batch[index];
      }
      _autoExaminedCount = end;
      _autoRejectedNoSimulation = end - preliminary.length;
      if (!mounted) return const <MatchModel>[];
      setState(() {
        _processed = _autoExaminedCount;
        _total = preliminaryFixtures.length;
      });
    }
    if (preliminary.isEmpty) {
      _autoDeepCount = 0;
      return const <MatchModel>[];
    }
    final shortlist = drawOnly
        ? _xPremiumService.shortlist(
            preliminary.map((entry) => preliminaryDraws[entry.fixtureId]!),
            limit: desiredDeep,
          )
        : selector.shortlist(
            candidates: preliminary,
            requestedCount: _topCount,
            maxDeepAnalyses: maxDeep,
          );
    _autoDeepCount = shortlist.length;
    return [for (final id in shortlist) byId[id]!];
  }

  Future<void> _loadHistoricalEvidenceReadOnly() async {
    // P21W: un report locale da soli incontri risolti, mai un
    // aggiustamento ai pronostici o alle quote del ranking.
    try {
      final history = SmartBetAnalysisHistoryStore.instance;
      await history.initialize();
      final report = const SmartBetLeagueMarketReliabilityService().evaluate(
        records: history.records,
        asOf: DateTime.now(),
      );
      if (!mounted) return;
      setState(() => _historicalEvidence = report);
    } catch (error) {
      debugPrint('P21W historic evidence unavailable: $error');
    }
  }

  Future<void> _findXPremium() async {
    if (_loading) return;
    setState(() {
      _historicalEvidence = null;
      _loading = true;
      _processed = 0;
      _total = 0;
      _errors = 0;
      _errorMessage = null;
      _xPremiumResults.clear();
      _results.clear();
      _systemResults.clear();
    });
    final resultByFixture = <int, _XPremiumDisplayItem>{};
    try {
      await _loadHistoricalEvidenceReadOnly();
      if (!mounted) return;
      final matches = await _automaticCandidatePool(drawOnly: true);
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(
          () => _errorMessage = _autoAvailableCount == 0
              ? 'Nessuna partita futura disponibile nei filtri scelti.'
              : 'Tra le $_autoExaminedCount partite esaminate, nessuna '
                  'dispone dei dati necessari per una simulazione attendibile. '
                  'Prova un periodo più ampio o altri campionati.',
        );
        return;
      }
      setState(() {
        _processed = 0;
        _total = matches.length;
      });
      for (var start = 0; start < matches.length; start += _batchSize) {
        final end = math.min(start + _batchSize, matches.length);
        final batch = matches.sublist(start, end);
        final analyzed = await Future.wait(
          batch.map((match) async {
            if (!_isUpcoming(match)) {
              return _XPremiumDisplayItem(
                match: match,
                assessment: SmartBetXPremiumAssessment.unavailable(
                  fixtureId: match.fixtureId,
                  reason:
                      'Partita gia iniziata: non generiamo previsioni retroattive.',
                ),
              );
            }
            try {
              // L'utente ha premuto AVVIA: cache, oppure una sola analisi
              // avanzata per partita. Niente richieste quote o Diego.
              var result = await _analysisCache.read(match.fixtureId);
              if (result == null ||
                  !SmartBetMultiMarketRankingService.hasSimulationInputs(result)) {
                result = await _aiService.analyzeMatch(
                  match,
                  runAudit: false,
                  automaticMode: false,
                );
                if (result.smartScore > 0) {
                  await _analysisCache.write(match.fixtureId, result);
                }
              }
              final assessment = _xPremiumService.assess(
                fixtureId: match.fixtureId,
                analysis: result,
              );
              // Registra anche le X meno favorevoli, soltanto con probabilita
              // nativa 1X2 verificabile. P21C conserva la prima previsione.
              if (assessment.nativeDraw != null && _isUpcoming(match)) {
                try {
                  await SmartBetAnalysisRegistrationService().registerSelection(
                    match: match,
                    smartBet: result,
                    source: SmartBetAnalysisSource.combinations,
                    smartBetMarket: 'X',
                    smartBetProbabilityPercent: result.drawProbability,
                  );
                } catch (error) {
                  debugPrint(
                    'X PREMIUM: registrazione shadow non riuscita: $error',
                  );
                }
              }
              return _XPremiumDisplayItem(match: match, assessment: assessment);
            } catch (error) {
              debugPrint(
                'X PREMIUM: analisi fixture ${match.fixtureId}: $error',
              );
              return _XPremiumDisplayItem(
                match: match,
                assessment: SmartBetXPremiumAssessment.unavailable(
                  fixtureId: match.fixtureId,
                ),
              );
            }
          }),
        );
        for (final item in analyzed) {
          resultByFixture[item.match.fixtureId] = item;
        }
        if (!mounted) return;
        setState(() {
          _processed = end;
          _errors = resultByFixture.values
              .where((item) => !item.assessment.hasSimulation)
              .length;
        });
      }
      final sorted = _xPremiumService.rank(
        resultByFixture.values.map((item) => item.assessment),
      );
      final simulable = sorted.where((entry) =>
          entry.hasSimulation).toList(growable: false);
      _autoRejectedNoSimulation += sorted.length - simulable.length;
      if (!mounted) return;
      setState(() {
        if (simulable.isEmpty) {
          _errorMessage =
              'Non sono disponibili simulazioni X valide nelle partite '
              'analizzate: mancano dati necessari, non verranno create '
              'probabilità artificiali.';
        }
        _xPremiumResults
          ..clear()
          ..addAll(
            simulable
                .take(_topCount)
                .map((entry) => resultByFixture[entry.fixtureId]!),
          );
      });
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage = _friendlyErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _automaticCountSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'QUANTE PARTITE VUOI?',
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '$_topCount',
              style: const TextStyle(
                color: Color(0xFF00C853),
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        Slider(
          value: _topCount.toDouble(),
          min: 3,
          max: 15,
          divisions: 12,
          label: '$_topCount partite',
          onChanged: _loading
              ? null
              : (value) => setState(() {
                  _topCount = value.round();
                  _xPremiumResults.clear();
                  _multiMarketResults.clear();
                }),
        ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('3', style: TextStyle(color: Colors.white54, fontSize: 11)),
            Text('15', style: TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ],
    );
  }

  Widget _xPremiumControls() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'X PREMIUM — INTELLIGENZA PAREGGI',
            style: TextStyle(
              color: Colors.orangeAccent,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Scegli solo il numero di partite. GoalVdLine ricerca automaticamente '
            'le X piu favorevoli nel periodo e nei campionati impostati, '
            'poi mostra anche quelle meno affidabili fino al numero richiesto.',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
          ),
          _automaticCountSelector(),
          const SizedBox(height: 8),
          const Text(
            'L’analisi parte solo premendo AVVIA. Esamina fino a 45 '
            'candidate preliminari e ne approfondisce al massimo 30. '
            'Nuove analisi possono consumare richieste API; nessuna quota guida il modello.',
            style: TextStyle(color: Colors.white54, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _xPremiumCard(_XPremiumDisplayItem item, int rank) {
    final assessment = item.assessment;
    final historyX = _historicalEvidence?.find(
      engine: SmartBetAnalysisEngine.smartBet,
      country: item.match.country,
      league: item.match.league,
      market: 'X',
    );
    final usableHistoryX = historyX != null &&
        historyX.evidenceLevel !=
            SmartBetLeagueMarketEvidenceLevel.insufficient;
    final green = assessment.priority;
    final color = green ? const Color(0xFF00C853) : Colors.orangeAccent;
    String display(double? probability) => probability == null
        ? 'N/D'
        : '${(probability * 100).toStringAsFixed(1)}%';
    final alternativesLabel = assessment.alternatives.entries
        .map(
          (entry) => '${entry.key} ${(entry.value * 100).toStringAsFixed(1)}%',
        )
        .join(' • ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AddToPersonalCouponButton(
            fixtureId: item.match.fixtureId.toString(),
            match: '${item.match.homeTeam} - ${item.match.awayTeam}',
            country: item.match.country,
            league: item.match.league,
            kickoffAt: DateTime.tryParse(item.match.date),
            market: 'X',
            source: 'X Premium',
            probability: item.assessment.simulatedDraw == null
                ? null : item.assessment.simulatedDraw! * 100,
          ),
          Text(
            '$rank. ${item.match.homeTeam} - ${item.match.awayTeam}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${item.match.league} • ${_formatDate(item.match.date)}',
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
          const SizedBox(height: 10),
          Text(
            'X simulata: ${display(assessment.simulatedDraw)}',
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'X del motore attuale: ${display(assessment.nativeDraw)} '
            '• Qualita dati: ${display(assessment.dataQuality)}',
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 5),
          Text(
            assessment.reason,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 5),
          Text(
            usableHistoryX
                ? 'Storico X nel campionato: '
                    '${historyX.observedAccuracyPercent.toStringAsFixed(1)}% '
                    'su ${historyX.sampleSize} incontri conclusi '
                    '(limite inferiore 95%: '
                    '${historyX.wilsonLower95Percent.toStringAsFixed(1)}%). '
                    'Non e una probabilita per questo incontro.'
                : 'Storico X nel campionato: dati insufficienti'
                    '${historyX == null ? '' : ' (${historyX.sampleSize} partite)'}.',
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
          if (assessment.alternatives.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Altri mercati per probabilita (non per convenienza): '
              '$alternativesLabel',
              style: const TextStyle(color: Colors.white60, fontSize: 10),
            ),
          ],
        ],
      ),
    );
  }

  Widget _xPremiumResultList() {
    final preferred = _xPremiumResults
        .where((item) => item.assessment.priority)
        .toList();
    final others = _xPremiumResults
        .where((item) => !item.assessment.priority)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 23),
        Text(
          'X PREMIUM: ${_xPremiumResults.length} simulate su $_topCount richieste',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Candidate disponibili: $_autoAvailableCount • preliminari esaminate: '
          '$_autoExaminedCount • analisi approfondite: $_autoDeepCount '
          '• non simulabili: $_autoRejectedNoSimulation',
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
        const SizedBox(height: 6),
        const Text(
          'La priorità richiede una X simulata di almeno il 30% e qualità dei dati di almeno il 60%.',
          style: TextStyle(color: Colors.white54, fontSize: 11),
        ),
        const SizedBox(height: 14),
        Text(
          'X PRIORITARIE (${preferred.length})',
          style: const TextStyle(
            color: Color(0xFF00C853),
            fontWeight: FontWeight.bold,
          ),
        ),
        if (preferred.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              _xPremiumService.noPriorityReason(
                _xPremiumResults.map((item) => item.assessment),
              ),
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        GoalVdLineCompetitionGroups<_XPremiumDisplayItem>(
          namespace: 'x-premium-priority',
          items: preferred,
          countryOf: (item) => item.match.country,
          leagueOf: (item) => item.match.league,
          dateOf: (item) => item.match.date,
          itemBuilder: (_, item) =>
              _xPremiumCard(item, _xPremiumResults.indexOf(item) + 1),
        ),
        const SizedBox(height: 10),
        Text(
          'ALTRE PARTITE (${others.length})',
          style: const TextStyle(
            color: Colors.orangeAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        GoalVdLineCompetitionGroups<_XPremiumDisplayItem>(
          namespace: 'x-premium-other',
          items: others,
          countryOf: (item) => item.match.country,
          leagueOf: (item) => item.match.league,
          dateOf: (item) => item.match.date,
          itemBuilder: (_, item) =>
              _xPremiumCard(item, _xPremiumResults.indexOf(item) + 1),
        ),
      ],
    );
  }

  // ============================================================
  // P21K — RANKING MULTIMERCATO DELLE PARTITE SCELTE
  // ============================================================

  Future<void> _findMultiMarketRanking() async {
    if (_loading || _multiMarketFamilies.isEmpty) return;
    setState(() {
      _historicalEvidence = null;
      _loading = true;
      _processed = 0;
      _total = 0;
      _errors = 0;
      _errorMessage = null;
      _multiMarketResults.clear();
      _results.clear();
      _systemResults.clear();
    });
    final analyzed = <int, SmartBetMultiMarketFixture>{};
    try {
      await _loadHistoricalEvidenceReadOnly();
      if (!mounted) return;
      final matches = await _automaticCandidatePool(drawOnly: false);
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(
          () => _errorMessage = _autoAvailableCount == 0
              ? 'Nessuna partita futura disponibile nei filtri scelti.'
              : 'Tra le $_autoExaminedCount partite esaminate, nessuna '
                  'dispone dei dati necessari per una simulazione attendibile. '
                  'Prova un periodo più ampio o altri campionati.',
        );
        return;
      }
      setState(() {
        _processed = 0;
        _total = matches.length;
      });
      for (var start = 0; start < matches.length; start += _batchSize) {
        final end = math.min(start + _batchSize, matches.length);
        final batch = matches.sublist(start, end);
        final items = await Future.wait(
          batch.map((match) async {
            if (!_isUpcoming(match)) {
              return SmartBetMultiMarketFixture(
                fixtureId: match.fixtureId,
                analysis: null,
              );
            }
            try {
              var result = await _analysisCache.read(match.fixtureId);
              if (result == null ||
                  !SmartBetMultiMarketRankingService.hasSimulationInputs(result)) {
                result = await _aiService.analyzeMatch(
                  match,
                  runAudit: false,
                  automaticMode: false,
                );
                if (result.smartScore > 0) {
                  await _analysisCache.write(match.fixtureId, result);
                }
              }
              return SmartBetMultiMarketFixture(
                fixtureId: match.fixtureId,
                analysis: result,
              );
            } catch (error) {
              debugPrint('P21K: fixture ${match.fixtureId}: $error');
              return SmartBetMultiMarketFixture(
                fixtureId: match.fixtureId,
                analysis: null,
              );
            }
          }),
        );
        for (final item in items) {
          analyzed[item.fixtureId] = item;
        }
        if (!mounted) return;
        setState(() {
          _processed = end;
          _errors = analyzed.values
              .where((item) => item.analysis == null)
              .length;
        });
      }
      // La ranking API limita un singolo gruppo a 15 fixture: confrontiamo
      // separatamente le candidate della shortlist (fino a 30) e ordiniamo
      // globalmente con gli stessi criteri, senza modificare il contratto.
      final ranked = <SmartBetRankedMultiMarketFixture>[];
      for (final match in matches) {
        ranked.addAll(
          _multiMarketRanker.rank(
            selectedMatches: [analyzed[match.fixtureId]!],
            families: _multiMarketFamilies.toList(growable: false),
          ),
        );
      }
      ranked.sort((a, b) {
        final band = a.band.index.compareTo(b.band.index);
        if (band != 0) return band;
        final probability = (b.selection?.probability ?? -1).compareTo(
          a.selection?.probability ?? -1,
        );
        if (probability != 0) return probability;
        final quality = (b.dataQuality ?? -1).compareTo(a.dataQuality ?? -1);
        return quality != 0 ? quality : a.fixtureId.compareTo(b.fixtureId);
      });
      final matchesById = {for (final match in matches) match.fixtureId: match};

      // Usa la registrazione gia esistente per le selezioni supportate.
      // Lo snapshot P21C salva anche le probabilita delle alternative note.
      for (final item in ranked) {
        final match = matchesById[item.fixtureId]!;
        final analysis = analyzed[item.fixtureId]?.analysis;
        final selection = item.selection;
        if (analysis == null || selection == null || !_isUpcoming(match))
          continue;
        try {
          final originalProbability = _probabilityFor(
            analysis,
            selection.market,
          );
          if (originalProbability > 0 && originalProbability <= 100) {
            await SmartBetAnalysisRegistrationService().registerSelection(
              match: match,
              smartBet: analysis,
              source: SmartBetAnalysisSource.combinations,
              smartBetMarket: selection.market,
              smartBetProbabilityPercent: originalProbability,
            );
          }
        } catch (error) {
          debugPrint('P21K shadow registration ${match.fixtureId}: $error');
        }
      }
      // Una partita senza xG non deve mai consumare uno dei posti richiesti.
      // Le scartate restano nel conteggio diagnostico, non nella classifica.
      final simulable = ranked.where((item) => item.selection != null)
          .toList(growable: false);
      _autoRejectedNoSimulation += ranked.length - simulable.length;
      if (!mounted) return;
      setState(() {
        if (simulable.isEmpty) {
          _errorMessage =
              'Nessuna simulazione multimercato valida tra le partite '
              'approfondite. Le fixture senza xG sono escluse, '
              'non conteggiate come pronostici.';
        }
        _multiMarketResults
          ..clear()
          ..addAll(
            simulable
                .take(_topCount)
                .map(
                  (item) => _MultiMarketDisplayItem(
                    match: matchesById[item.fixtureId]!,
                    ranking: item,
                  ),
                ),
          );
      });
    } catch (error) {
      if (mounted) setState(() => _errorMessage = _friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _multiMarketControls() {
    const allFamilies = [
      '1X2',
      'DOPPIA CHANCE',
      'OVER',
      'UNDER',
      'GOAL',
      'MULTIGOL',
      'SEGNA',
      'MERCATI OPPURE',
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF00C853).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ANALISI MULTIMERCATO — MAX 3 FAMIGLIE',
            style: TextStyle(
              color: Color(0xFF00C853),
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Scegli quante partite vuoi. GoalVdLine le individua '
            'automaticamente nei campionati e nel periodo selezionati. '
            'Le stime sono sportive, senza quote.',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final family in allFamilies)
                FilterChip(
                  label: Text(family),
                  selected: _multiMarketFamilies.contains(family),
                  onSelected: _loading
                      ? null
                      : (selected) {
                          if (selected && _multiMarketFamilies.length >= 3)
                            return;
                          setState(() {
                            if (selected) {
                              _multiMarketFamilies.add(family);
                            } else {
                              _multiMarketFamilies.remove(family);
                            }
                            _multiMarketResults.clear();
                          });
                        },
                ),
            ],
          ),
          _automaticCountSelector(),
          const SizedBox(height: 8),
          const Text(
            'Il pulsante AVVIA e l unico che avvia nuove analisi. '
            'Senza quote si ordina per probabilita stimata, non per rendimento.',
            style: TextStyle(color: Colors.white54, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _multiMarketResultList() {
    final primary = _multiMarketResults
        .where((x) => x.ranking.band == SmartBetFixtureBand.priority)
        .toList();
    final others = _multiMarketResults
        .where((x) => x.ranking.band != SmartBetFixtureBand.priority)
        .toList();
    Widget card(_MultiMarketDisplayItem item) {
      final selection = item.ranking.selection;
      final quality = item.ranking.dataQuality;
      final priority = item.ranking.band == SmartBetFixtureBand.priority;
      final color = priority ? const Color(0xFF00C853) : Colors.orangeAccent;
      final historical = selection == null
          ? null
          : _historicalEvidence?.find(
              engine: SmartBetAnalysisEngine.smartBet,
              country: item.match.country,
              league: item.match.league,
              market: selection.market,
            );
      final hasHistoricalSample = historical != null &&
          historical.evidenceLevel !=
              SmartBetLeagueMarketEvidenceLevel.insufficient;
      final alternatives = item.ranking.alternatives
          .map(
            (option) =>
                '${option.market} '
                '${(option.probability * 100).toStringAsFixed(1)}%',
          )
          .join(' • ');
      final familyLeaders = item.ranking.familyLeaders.entries
          .map((entry) =>
              '${entry.key}: ${entry.value.market} '
              '${(entry.value.probability * 100).toStringAsFixed(1)}%')
          .join(' • ');
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1F2937),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (selection != null)
              Align(
                alignment: Alignment.centerRight,
                child: AddToPersonalCouponButton(
                  fixtureId: item.match.fixtureId.toString(),
                  match: '${item.match.homeTeam} - ${item.match.awayTeam}',
                  country: item.match.country,
                  league: item.match.league,
                  kickoffAt: DateTime.tryParse(item.match.date),
                  market: selection.market,
                  source: 'Ranking Multimercato',
                  probability: selection.probability * 100,
                ),
              ),
            Text(
              '${item.match.homeTeam} - ${item.match.awayTeam}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              item.match.league,
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
            const SizedBox(height: 7),
            Text(
              selection == null
                  ? 'Nessuna simulazione valida'
                  : '${selection.market} • '
                        '${(selection.probability * 100).toStringAsFixed(1)}%',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
            Text(
              'Qualita dati: ${quality == null ? 'N/D' : '${(quality * 100).toStringAsFixed(0)}%'} '
              '• ${item.ranking.reason}',
              style: const TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 5),
            Text(
              hasHistoricalSample
                  ? 'Storico ${selection!.market} in ${item.match.league}: '
                      '${historical.observedAccuracyPercent.toStringAsFixed(1)}% '
                      'su ${historical.sampleSize} partite risolte '
                      '(limite inferiore 95%: '
                      '${historical.wilsonLower95Percent.toStringAsFixed(1)}%). '
                      'Non è la probabilità di questa partita.'
                  : 'Storico per questo mercato/campionato: '
                      'dati insufficienti'
                      '${historical == null ? '' : ' (${historical.sampleSize} partite)'}.',
              style: const TextStyle(color: Colors.white54, fontSize: 10),
            ),
            if (familyLeaders.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Migliore per famiglia: $familyLeaders',
                style: const TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ],
            if (alternatives.isNotEmpty)
              Text(
                'Alternative: $alternatives',
                style: const TextStyle(color: Colors.white54, fontSize: 10),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          'MULTIMERCATO: ${_multiMarketResults.length} simulate su $_topCount richieste',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          'Candidate disponibili: $_autoAvailableCount • preliminari esaminate: '
          '$_autoExaminedCount • analisi approfondite: $_autoDeepCount '
          '• non simulabili: $_autoRejectedNoSimulation',
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
        const Text(
          'Ranking statistico senza quote bookmaker o Auditor sportivo. '
          'Verde: probabilita simulata almeno 70% e qualita dati almeno 65%. '
          'Le stime OR non implicano quote disponibili.',
          style: TextStyle(color: Colors.white54, fontSize: 10),
        ),
        const SizedBox(height: 10),
        Text(
          'PIU PROBABILI • SIMULAZIONE (${primary.length})',
          style: const TextStyle(
            color: Color(0xFF00C853),
            fontWeight: FontWeight.bold,
          ),
        ),
        GoalVdLineCompetitionGroups<_MultiMarketDisplayItem>(
          namespace: 'multimarket-priority',
          items: primary,
          countryOf: (item) => item.match.country,
          leagueOf: (item) => item.match.league,
          dateOf: (item) => item.match.date,
          itemBuilder: (_, item) => card(item),
        ),
        const SizedBox(height: 12),
        Text(
          'ALTRE PARTITE (${others.length})',
          style: const TextStyle(
            color: Colors.orangeAccent,
            fontWeight: FontWeight.bold,
          ),
        ),
        GoalVdLineCompetitionGroups<_MultiMarketDisplayItem>(
          namespace: 'multimarket-other',
          items: others,
          countryOf: (item) => item.match.country,
          leagueOf: (item) => item.match.league,
          dateOf: (item) => item.match.date,
          itemBuilder: (_, item) => card(item),
        ),
      ],
    );
  }

  // ============================================================
  // SCANSIONE
  // ============================================================

  /// Observation-only: a single market or every market in one chosen family.
  /// No prices, coupon creation, learning registration or official rankings.
  Future<void> _findObservationalMarkets({int offset = 0}) async {
    if (_loading) return;
    final family = _allExtraMarketFamily;
    final comparesAll = family != null;
    if (!comparesAll &&
        (_selectedMarkets.length != 1 ||
         !GoalVdLineExtraMarketsService.isExtraMarket(_selectedMarket))) {
      return;
    }

    final chosenMarkets = comparesAll
        ? GoalVdLineExtraMarketGroups.marketsFor(family, groupId: _allExtraGroupId)
        : <String>[_selectedMarket];
    if (chosenMarkets.isEmpty || !chosenMarkets.every(GoalVdLineExtraMarketGroups.isPossible)) return;
    final isHalf = chosenMarkets.first.startsWith('1T ') ||
        chosenMarkets.first.startsWith('2T ');
    final researchMarkets = chosenMarkets.where(GoalVdLineExtraMarketsService.supportsHalfResearch).toList();
    final useHalfResearch = researchMarkets.isNotEmpty;
    // Hidden families cannot be selected through a stale UI state.
    if (!GoalVdLineExtraMarketsService.visibleFamilies.any((f) =>
        GoalVdLineExtraMarketsService.marketFamilies[f]!
            .contains(chosenMarkets.first))) return;
    const extraService = GoalVdLineExtraMarketsService();
    final scope = _currentObservationScope;
    final timer = Stopwatch()..start();
    final continuing = offset > 0 && _observationScope == scope &&
        _observationSnapshot.isNotEmpty;

    setState(() {
      if (!continuing) _observationSnapshot = const [];
      _observationScope = scope;
      _observationEligible = 0;
      _observationOffset = 0;
      _observationNumeric = 0;
      _observationAnalyzed = 0;
      _observationNeedsTimeline = false;
      _observationMissingEvidence = null;
      _observationCooldown = false;
      _observationPageResults.clear();
      _loading = true;
      _checkingOdds = false;
      _processed = 0;
      _total = 0;
      _errors = 0;
      _errorMessage = null;
      _results.clear();
      _sportsOnlyPreview.clear();
      _specialMarketObservations.clear();
      _systemResults.clear();
    });
    try {
      final matches = continuing
          ? _observationSnapshot
          : _eligibleFixtures(await _loadMatchesForSelectedPeriod());
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(() => _errorMessage =
            'Nessuna partita futura compatibile con i filtri selezionati.');
        return;
      }
      // Bounded page across competitions, using the existing team form cache.
      final unique = <int, MatchModel>{
        for (final match in matches) match.fixtureId: match,
      }.values.toList();
      final ordered = continuing
          ? _observationSnapshot
          : const SmartBetAutoFixtureSelectionService()
              .diversifiedPreliminary<MatchModel>(
                candidates: unique,
                competitionKeyOf: CompetitionFilterSheet.keyFor,
                limit: unique.length,
              );
      final start = offset >= 0 && offset < ordered.length ? offset : 0;
      final page = ordered.skip(start).take(_observationPageSize).toList();
      final eventMarkets = chosenMarkets.where(GoalVdLineVerifiedGoalTimeline.requiresTimeline).toList();
      final eventOnly = eventMarkets.length == chosenMarkets.length;
      List<GoalVdLineEventSample> eventHistory = const [];
      if (eventMarkets.isNotEmpty) {
        try {
          eventHistory = await GoalVdLineEventStudyStore.instance.read();
        } catch (error) {
          debugPrint('B84 event history unavailable: $error');
          if (mounted) setState(() => _observationMissingEvidence = 'Archivio cronologie non leggibile.');
        }
      }
      if (!mounted) return;
      setState(() {
        _observationSnapshot = ordered;
        _observationEligible = ordered.length;
        _observationOffset = start;
        _total = page.length;
        _observationNeedsTimeline = eventMarkets.isNotEmpty;
      });
      final observations = <_SpecialMarketObservation>[];
      final archive = <GoalVdLineExtraObservation>[];
      List<GoalVdLineExtraObservation> researchHistory = const [];
      if (useHalfResearch) {
        try {
          researchHistory = await GoalVdLineExtraObservationStore.instance.read();
        } catch (error) {
          debugPrint('B83 half-time research history unavailable: $error');
        }
      }

      final researchAsOf = DateTime.now();
      final researchByLeague = <int, List<GoalVdLineExtraObservation>>{};
      // Exclude the whole target page, also if a provider has rescheduled
      // an old fixture ID. Shared league profiles cannot train on any target.
      final targetIds = page.map((match) => match.fixtureId).toSet();
      for (final record in researchHistory) {
        if (targetIds.contains(record.fixtureId)) continue;
        (researchByLeague[record.leagueId] ??= []).add(record);
      }
      final leagueProfiles = <int, GoalVdLineHalfTimeProfile?>{};
      for (final match in page) {
        if (!mounted) return;
        // A previously eligible fixture may have kicked off between pages.
        if (!_isUpcoming(match)) {
          setState(() {
            _processed++;
            _errors++;
          });
          continue;
        }
        if (!eventOnly && ApiRateLimiter.isCoolingDown) {
          setState(() => _observationCooldown = true);
          break;
        }
        try {
          List<GoalVdLineExtraMarketEstimate> estimates;
          List<GoalVdLineExtraMarketEstimate> shadowEstimates = const [];
          List<GoalVdLineExtraMarketEstimate> teamEstimates = const [];
          final eventEstimates = eventMarkets.isEmpty
              ? const <GoalVdLineExtraMarketEstimate>[]
              : const GoalVdLineEventForecastService().estimate(
                  samples: eventHistory, leagueId: match.leagueId,
                  fixtureId: match.fixtureId, homeId: match.homeTeamId,
                  awayId: match.awayTeamId, asOf: researchAsOf, markets: eventMarkets);
          if (eventOnly) {
            estimates = eventEstimates.toList();
          } else {
            final analysis = await SmartCore.analyze(match);
            estimates = isHalf
                ? extraService.halfTimeScenarios(analysis)
                    .where((value) => chosenMarkets.contains(value.market))
                    .toList()
                : extraService.goalScenarios(analysis, chosenMarkets);
            if (useHalfResearch) {
              List<GoalVdLineExtraMarketEstimate> researchEstimates(double homeShare, double awayShare, String evidence) => isHalf
                  ? extraService.halfTimeScenarios(analysis, firstHalfShare: homeShare,
                    awayFirstHalfShare: awayShare, empiricalEvidence: evidence)
                    .where((value) => researchMarkets.contains(value.market)).toList()
                  : extraService.goalScenarios(analysis, researchMarkets,
                    firstHalfShare: homeShare, awayFirstHalfShare: awayShare,
                    empiricalEvidence: evidence);
              final leagueHistory = researchByLeague[match.leagueId] ?? const <GoalVdLineExtraObservation>[];
              // Every eligible target is still pre-match at researchAsOf;
              // verified training outcomes predate that snapshot.
              final profile = leagueProfiles.putIfAbsent(match.leagueId, () =>
                  const GoalVdLineHalfTimeResearch().profile(
                    leagueHistory, leagueId: match.leagueId,
                    fixtureId: match.fixtureId, asOf: researchAsOf,
                  ));
              if (profile != null) {
                shadowEstimates = researchEstimates(profile.firstHalfShare,
                  profile.firstHalfShare, profile.evidence);
              }
              final team = const GoalVdLineTeamHalfResearch().profile(
                leagueHistory, homeId: match.homeTeamId, awayId: match.awayTeamId,
                fixtureId: match.fixtureId, leagueId: match.leagueId,
                asOf: researchAsOf, prior: profile?.firstHalfShare ?? 0.45,
              );
              if (team != null) {
                teamEstimates = researchEstimates(team.homeShare, team.awayShare, team.evidence);
              }
            }
          }
          if (!eventOnly && eventEstimates.isNotEmpty) {
            estimates = [
              ...estimates.where((e) => !GoalVdLineVerifiedGoalTimeline.requiresTimeline(e.market)),
              ...eventEstimates,
            ];
          }
          _observationAnalyzed++;
          if (comparesAll) {
            estimates.sort((a, b) => (b.probabilityPercent ?? -1)
                .compareTo(a.probabilityPercent ?? -1));
          }
          if (estimates.isNotEmpty) {
            archive.addAll(GoalVdLineExtraObservation.capture(
              match, estimates.where((e) => !GoalVdLineVerifiedGoalTimeline.requiresTimeline(e.market)).toList(),
              recordedAt: DateTime.now(),
            ));
            archive.addAll(GoalVdLineExtraObservation.capture(
              match, eventEstimates, recordedAt: DateTime.now(),
              version: GoalVdLineExtraObservation.eventVersion,
            ));
            archive.addAll(GoalVdLineExtraObservation.capture(
              match, shadowEstimates, recordedAt: DateTime.now(),
              version: GoalVdLineExtraObservation.empiricalHalfVersion,
            ));
            archive.addAll(GoalVdLineExtraObservation.capture(
              match, teamEstimates, recordedAt: DateTime.now(),
              version: GoalVdLineExtraObservation.teamHalfVersion,
            ));
            observations.add(_SpecialMarketObservation(
              match: match,
              estimates: estimates,
              comparesAll: comparesAll,
              shadowEstimates: shadowEstimates,
              teamEstimates: teamEstimates,
            ));
          }
        } catch (error) {
          debugPrint('B81 observation skipped ${match.fixtureId}: $error');
          _errors++;
        }
        if (mounted) {
          setState(() => _processed++);
          if (!eventOnly && ApiRateLimiter.isCoolingDown) {
            setState(() => _observationCooldown = true);
            break;
          }
        }
      }
      // Save every numeric pre-kickoff observation, not just displayed picks.
      // A failure is disclosed without losing the statistical comparison.
      try {
        if (archive.isNotEmpty) {
          await GoalVdLineExtraObservationStore.instance.append(archive);
        }
      } catch (error) {
        debugPrint('B82 observational archive unavailable: $error');
        if (mounted) {
          setState(() => _errorMessage =
              'Analisi disponibile; archivio sperimentale non salvato.');
        }
      }
      // Sort only scenarios that actually have comparable numeric estimates.
      // If all entries are N/D, retain fixture order and show no leader.
      observations.sort((a, b) => (b.probabilityPercent ?? -1)
          .compareTo(a.probabilityPercent ?? -1));
      if (!mounted) return;
      setState(() {
        _observationNumeric = observations
            .where((item) => item.probabilityPercent != null).length;
        _observationPageResults
          ..clear()
          ..addAll(observations);
        _applyObservationFilter();
      });
      debugPrint('B83 observation: eligible=$_observationEligible '
          'offset=$_observationOffset examined=$_processed '
          'numeric=$_observationNumeric errors=$_errors '
          'cooldown=$_observationCooldown ms=${timer.elapsedMilliseconds}');
    } catch (error) {
      if (mounted) {
        setState(() => _errorMessage =
            'Analisi sperimentale non riuscita: $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _findCombinations() async {
    if (_isSpecialSelected) {
      await _findObservationalMarkets();
      return;
    }
    if (_loading) {
      return;
    }
    if (_selectedMarkets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Seleziona almeno un mercato.')),
      );
      return;
    }

    setState(() {
      _loading = true;
      _checkingOdds = false;
      _processed = 0;
      _total = 0;
      _errors = 0;
      _errorMessage = null;
      _results.clear();
      _sportsOnlyPreview.clear();
      _combinationRankingCache.clear();
      _historicalEvidence = null;
      _systemResults.clear();
      _selectedSystemIndex = 0;
      _combinationFixtureCount = 0;
      _combinationSportsCount = 0;
      _combinationDeepCount = 0;
      _combinationQuotedCount = 0;
      _combinationAuditRejected = 0;
    });

    try {
      // B65: lo storico del ranking viene letto anche nelle Combinazioni.
      // E' solo informativo e non modifica probabilita o scelte del motore.
      await _loadHistoricalEvidenceReadOnly();
      if (!mounted) return;
      // Legge la STESSA preferenza sul dispositivo gia usata da GoalVdLine.
      // Nessuna chiamata AI aggiuntiva e nessuna modifica allo storico.
      final learningSession = await const SmartBetSharedLocalLearningService()
          .prepare();
      final allMatches = await _loadMatchesForSelectedPeriod();

      final matches = _eligibleFixtures(allMatches);

      if (!mounted) {
        return;
      }

      setState(() {
        _total = matches.length;
        _combinationFixtureCount = matches.length;
      });

      if (matches.isEmpty) {
        setState(() {
          _loading = false;
          _checkingOdds = false;
          _errorMessage = _selectedCompetitionKeys.isEmpty
              ? 'Nessuna partita futura compatibile con il Palinsesto '
                  'Italia nel periodo scelto. Puoi cambiare periodo '
                  'o disattivare il filtro.'
              : 'Nessuna partita futura dei campionati selezionati '
                  'è compatibile con i filtri e il periodo scelto. '
                  'Modifica i campionati o il periodo.';
        });
        return;
      }

      final allCandidates = <_CombinationCandidate>[];

      for (var start = 0; start < matches.length; start += _batchSize) {
        if (!mounted) {
          return;
        }

        final end = (start + _batchSize).clamp(0, matches.length);

        final batch = matches.sublist(start, end);

        final analyzed = await Future.wait(
          batch.map((match) async {
            try {
              final analysis = await SmartCore.analyze(match);

              if (_selectedMarket == 'COMBO CHANCE') {
                final combos = _comboChances(analysis);

                if (combos.isEmpty) {
                  return null;
                }

                final bestCombo = combos.first;

                return _CombinationCandidate(
                  match: match,
                  analysis: analysis,
                  market: bestCombo.label,
                  probability: bestCombo.probability,
                );
              }

              final probability = _multiMarketMode
                  ? SmartBetMultiMarketSelectionService.searchProbability(
                      analysis: analysis,
                      families: _selectedMarkets,
                    )
                  : _searchProbabilityFor(analysis, _selectedMarket);

              return _CombinationCandidate(
                match: match,
                analysis: analysis,
                market: _selectedMarket,
                probability: probability,
              );
            } catch (_) {
              return null;
            }
          }),
        );

        var batchErrors = 0;

        for (final item in analyzed) {
          if (item == null) {
            batchErrors++;
            continue;
          }

          if (item.probability <= 0) {
            continue;
          }

          if (item.analysis.smartScore < _minimumSmartScore) {
            continue;
          }

          allCandidates.add(item);
        }

        allCandidates.sort((a, b) {
          final probabilityCompare = b.probability.compareTo(a.probability);

          if (probabilityCompare != 0) {
            return probabilityCompare;
          }

          return b.analysis.smartScore.compareTo(a.analysis.smartScore);
        });

        if (!mounted) {
          return;
        }

        setState(() {
          _processed = end;
          _errors += batchErrors;
        });
      }

      if (!mounted) {
        return;
      }

      allCandidates.sort((a, b) {
        final probabilityCompare = b.probability.compareTo(a.probability);

        if (probabilityCompare != 0) {
          return probabilityCompare;
        }

        return b.analysis.smartScore.compareTo(a.analysis.smartScore);
      });

      _combinationSportsCount = allCandidates.length;
      final candidatesForOdds = <_CombinationCandidate>[];

      if (_selectedMarket == 'COMBO CHANCE') {
        // COMBO CHANCE resta separata: è un mercato derivato dal modello
        // con probabilità congiunta Poisson e senza quota reale obbligatoria.
        candidatesForOdds.addAll(allCandidates);
      } else {
        final isFamilyMarket =
            _multiMarketMode || _isFamilyMarket(_selectedMarket);

        // v1.2.1 — admissione alla deep analysis esclusivamente sportiva.
        //
        // Anche OVER / UNDER / CASA SEGNA / OSPITE SEGNA vengono ammessi
        // senza consultare quote o bookmaker.
        final advancedCount = _advancedShortlistSize(allCandidates.length);
        final advancedInput = allCandidates.take(advancedCount).toList();

        // v1.2.1 — la shortlist definita sopra è già il limite di costo.
        // Non applichiamo un secondo taglio basato sul numero finale richiesto:
        // l'analisi avanzata deve poter rivalutare un pool realmente ampio.
        const advancedBatchSize = 4;

        for (
          var start = 0;
          start < advancedInput.length;
          start += advancedBatchSize
        ) {
          final end = math.min(start + advancedBatchSize, advancedInput.length);
          final batch = advancedInput.sublist(start, end);

          final analyzedBatch = await Future.wait(
            batch.map((candidate) async {
              try {
                final cachedResult = await _analysisCache.read(
                  candidate.match.fixtureId,
                );

                final AnalysisResult advancedResult;

                if (cachedResult != null) {
                  debugPrint(
                    'SMARTBET COMBINATIONS CACHE HIT: '
                    '${candidate.match.fixtureId}',
                  );

                  advancedResult = cachedResult;
                } else {
                  debugPrint(
                    'SMARTBET COMBINATIONS CACHE MISS: '
                    '${candidate.match.fixtureId}',
                  );

                  advancedResult = await _aiService.analyzeMatch(
                    candidate.match,
                    runAudit: false,
                    automaticMode: true,
                  );

                  if (advancedResult.smartScore > 0) {
                    await _analysisCache.write(
                      candidate.match.fixtureId,
                      advancedResult,
                    );
                  }
                }

                if (advancedResult.smartScore <= 0) {
                  return null;
                }

                // La deep analysis resta completamente odds-blind.
                //
                // Per un mercato-famiglia manteniamo la famiglia richiesta
                // e ricalcoliamo tutte le sue varianti con il nuovo risultato.
                final actualMarket = _selectedMarket;

                final familyOptions =
                    !_multiMarketMode &&
                        isFamilyMarket &&
                        _selectedMarket != 'HANDICAP EUROPEO'
                    ? _familyOptions(_selectedMarket)
                          .map(
                            (option) => _FamilyOptionDetail(
                              market: option,
                              probability: _probabilityFor(
                                advancedResult,
                                option,
                              ),
                            ),
                          )
                          .toList(growable: false)
                    : const <_FamilyOptionDetail>[];

                final probability = _multiMarketMode
                    ? SmartBetMultiMarketSelectionService.searchProbability(
                        analysis: advancedResult,
                        families: _selectedMarkets,
                      )
                    : isFamilyMarket
                    ? _searchProbabilityFor(advancedResult, _selectedMarket)
                    : _probabilityFor(advancedResult, actualMarket);

                if (probability <= 0 ||
                    advancedResult.smartScore < _minimumSmartScore) {
                  return null;
                }

                return _CombinationCandidate(
                  match: candidate.match,
                  analysis: advancedResult,
                  market: actualMarket,
                  probability: probability,
                  odd: candidate.odd,
                  bookmaker: candidate.bookmaker,
                  familyOptions: familyOptions,
                );
              } catch (_) {
                return null;
              }
            }),
          );

          candidatesForOdds.addAll(
            analyzedBatch.whereType<_CombinationCandidate>(),
          );

          if (!mounted) {
            return;
          }
        }

        // v1.2.1 — Combinazioni: l'utente ha già scelto il mercato.
        // Ordine sportivo: Probability -> Reliability -> Smart Score.
        // Quote e Local Auditor restano strati successivi.
        candidatesForOdds.sort(_combinationSportsCompare);
      }

      _combinationDeepCount = candidatesForOdds.length;
      if (candidatesForOdds.isEmpty) {
        if (!mounted) {
          return;
        }

        setState(() {
          _loading = false;
          _checkingOdds = false;
          _errorMessage = _aiService.aiServiceUnavailable
              ? _aiService.aiServiceUnavailableMessage
              : _selectedMarket == 'COMBO CHANCE'
              ? 'Nessuna combinazione sufficientemente solida trovata.'
              : 'Nessuna candidata ha superato i controlli di qualità per il mercato scelto.';
        });
        return;
      }

      // Forecast visibility must not depend on a price feed. This is a
      // non-playable diagnostic view, kept separate from coupon _results.
      final sportsOnly = <_CombinationCandidate>[];
      for (final item in candidatesForOdds) {
        if (_multiMarketMode) {
          final ranked = SmartBetMultiMarketSelectionService.rankedSportsMarkets(
            analysis: item.analysis, families: _selectedMarkets,
          );
          if (ranked.isEmpty) continue;
          sportsOnly.add(_CombinationCandidate(
            match: item.match,
            analysis: item.analysis,
            market: ranked.first.market,
            probability: ranked.first.probability,
          ));
          continue;
        }
        if (_isFamilyMarket(_selectedMarket)) {
          final options = item.familyOptions
              .where((option) => option.probability > 0 && option.probability <= 100)
              .toList()
            ..sort((a, b) => b.probability.compareTo(a.probability));
          if (options.isEmpty) continue;
          final best = options.first;
          sportsOnly.add(_CombinationCandidate(
            match: item.match, analysis: item.analysis,
            market: best.market, probability: best.probability,
          ));
        } else if (item.probability > 0 && item.probability <= 100) {
          sportsOnly.add(_CombinationCandidate(
            match: item.match, analysis: item.analysis,
            market: item.market, probability: item.probability,
          ));
        }
      }
      sportsOnly.sort(_combinationSportsCompare);
      setState(() {
        _sportsOnlyPreview
          ..clear()
          ..addAll(sportsOnly
              .where((item) => _acceptsMarketProbability(item.probability))
              .take(_advancedShortlistSize(sportsOnly.length)));
        _checkingOdds = true;
      });

      final oddsService = OddsService();
      final bookmakerQuotedFixtures = <int>{};
      final validCandidates = <_CombinationCandidate>[];
      var quoteProviderUnavailable = false;
      // A provider cooldown is not proof that selected competitions have no
      // bookmaker markets. Read diagnostics already collected by OddsService.
      void inspectQuoteFailure(int fixtureId) {
        final diagnostic = oddsService.diagnosticFor(
          fixtureId: fixtureId,
          italianBookmakerOnly: _italyScheduleOnly,
        );
        final status = diagnostic?.status;
        if (status == OddsLookupStatus.quotaOrRateLimit ||
            status == OddsLookupStatus.providerCooldownActive ||
            status == OddsLookupStatus.upstreamUnavailable ||
            status == OddsLookupStatus.networkError) {
          quoteProviderUnavailable = true;
        }
      }
      final reserveCount = math.max(2, (_topCount * 0.50).ceil());

      final systemPoolTarget = math.min(
        candidatesForOdds.length,
        math.max(_topCount + 8, _topCount * 2),
      );

      final oddsTargetCount = _outputMode == _CombinationOutputMode.system
          ? systemPoolTarget
          : _selectedMarket == 'COMBO CHANCE'
          ? _topCount
          : math.min(candidatesForOdds.length, _topCount + reserveCount);

      debugPrint(
        'COMBINATIONS POOL TARGET | '
        'mode ${_outputMode.name} | '
        'requested $_topCount | '
        'odds target $oddsTargetCount',
      );

      try {
        for (final item in candidatesForOdds) {
          if (!mounted || validCandidates.length >= oddsTargetCount) {
            break;
          }

          if (!_multiMarketMode &&
              !_isFamilyMarket(_selectedMarket) &&
              !_acceptsMarketProbability(item.probability)) {
            continue;
          }

          if (_selectedMarket == 'COMBO CHANCE') {
            validCandidates.add(item);

            if (!mounted) {
              return;
            }

            setState(() {
              _results
                ..clear()
                ..addAll(validCandidates);
            });

            continue;
          }

          if (_multiMarketMode) {
            // P19C: una sola richiesta quote per fixture, dopo la deep analysis.
            final marketOdds = await oddsService.getFixtureMarketOdds(
              fixtureId: item.match.fixtureId,
              italianBookmakerOnly: _italyScheduleOnly,
            );
              inspectQuoteFailure(item.match.fixtureId);
            if (marketOdds == null) continue;
            if (marketOdds.bestByOutcome.isNotEmpty) {
              bookmakerQuotedFixtures.add(item.match.fixtureId);
            }

            final multiPick = SmartBetMultiMarketSelectionService.bestQuoted(
              analysis: item.analysis,
              odds: marketOdds,
              families: _selectedMarkets,
              minimumOdd: _minimumOdd,
            );
            if (multiPick == null ||
                multiPick.probability < 65 ||
                !_acceptsMarketProbability(multiPick.probability)) {
              continue;
            }

            validCandidates.add(
              _CombinationCandidate(
                match: item.match,
                analysis: item.analysis,
                market: multiPick.market,
                probability: multiPick.probability,
                odd: multiPick.odd,
                bookmaker: multiPick.bookmaker,
                highHandicapAlternative: SmartBetHighHandicapAlternativeService.find(
                  primaryMarket: multiPick.market,
                  analysis: item.analysis,
                  odds: marketOdds,
                  minimumProbability: math.max(65, _minimumMarketProbability),
                  minimumOdd: _minimumOdd,
                ),
                familyOptions: [
                  for (final option in multiPick.options)
                    _FamilyOptionDetail(
                      market: option.market,
                      probability: option.probability,
                      odd: option.odd,
                      bookmaker: option.bookmaker,
                    ),
                ],
              ),
            );
          } else if (_isFamilyMarket(_selectedMarket)) {
            // Le quote della famiglia entrano SOLO dopo la deep analysis.
            final marketOdds = await oddsService.getFixtureMarketOdds(
              fixtureId: item.match.fixtureId,
              italianBookmakerOnly: _italyScheduleOnly,
            );
              inspectQuoteFailure(item.match.fixtureId);

            if (marketOdds != null && marketOdds.bestByOutcome.isNotEmpty) {
              bookmakerQuotedFixtures.add(item.match.fixtureId);
            }
            final executableFamilyCandidate = _bestFamilyQuotedCandidate(
              candidate: item,
              marketOdds: marketOdds,
              family: _selectedMarket,
            );

            if (executableFamilyCandidate == null ||
                !_acceptsMarketProbability(
                  executableFamilyCandidate.probability,
                )) {
              continue;
            }

            validCandidates.add(executableFamilyCandidate);
          } else if (!_italyScheduleOnly && item.odd != null &&
              item.odd! > _minimumOdd &&
              item.bookmaker != null) {
            validCandidates.add(item);
          } else {
            final marketOdds = await oddsService.getFixtureMarketOdds(
              fixtureId: item.match.fixtureId,
              italianBookmakerOnly: _italyScheduleOnly,
            );
              inspectQuoteFailure(item.match.fixtureId);

            if (marketOdds != null && marketOdds.bestByOutcome.isNotEmpty) {
              bookmakerQuotedFixtures.add(item.match.fixtureId);
            }
            final bestOdd = marketOdds?.oddFor(item.market);

            // Quota reale assente o non superiore a 1.20: esclusa dalla schedina,
            // non dal pronostico sportivo.
            if (bestOdd == null || bestOdd.odd <= _minimumOdd) {
              continue;
            }

            validCandidates.add(
              _CombinationCandidate(
                match: item.match,
                analysis: item.analysis,
                market: item.market,
                probability: item.probability,
                odd: bestOdd.odd,
                bookmaker: bestOdd.bookmakerName,
                familyOptions: item.familyOptions,
                highHandicapAlternative: item.highHandicapAlternative,
              ),
            );
          }

          if (!mounted) {
            return;
          }

          setState(() {
            _results
              ..clear()
              ..addAll(validCandidates);
          });
        }
      } finally {
        oddsService.dispose();
      }

      if (_italyScheduleOnly) {
        // B65: verifica compatibilita di competizione E marchio.
        // Il feed internazionale NON certifica disponibilita sul sito .it.
        // Il filtro interviene solo dopo l'analisi sportiva.
        validCandidates.removeWhere(
          (pick) => !_marketAvailableInItalianFeed(pick),
        );
      }

      // P20A: correzioni locali SOLO sulle selezioni con quote reali.
      // Il modello, l'API e lo storico continuano a usare la stima originale.
      // Non correggiamo Combo Chance o mercati con rimborsi.
      if (learningSession != null && _selectedMarket != 'COMBO CHANCE') {
        final adjusted = <_CombinationCandidate>[];
        var appliedCount = 0;
        for (final pick in validCandidates) {
          final correction = SmartBetSharedLocalLearningService.evaluate(
            session: learningSession,
            market: pick.market,
            originalPercent: pick.probability,
            fixtureId: pick.match.fixtureId,
            hasRealOdd:
                pick.odd != null &&
                pick.odd!.isFinite &&
                pick.odd! > _minimumOdd,
          );
          if (!correction.applied) {
            adjusted.add(pick);
            continue;
          }
          appliedCount++;
          adjusted.add(
            _CombinationCandidate(
              match: pick.match,
              analysis: pick.analysis,
              market: pick.market,
              probability: correction.percent,
              originalProbability: correction.originalPercent,
              odd: pick.odd,
              bookmaker: pick.bookmaker,
              auditorStatus: pick.auditorStatus,
              familyOptions: pick.familyOptions,
              highHandicapAlternative: pick.highHandicapAlternative,
              dualAnalysis: pick.dualAnalysis,
            ),
          );
        }
        if (appliedCount > 0) {
          adjusted.sort(_combinationSportsCompare);
          validCandidates
            ..clear()
            ..addAll(adjusted);
          debugPrint(
            'COMBINAZIONI: $appliedCount correzioni locali '
            'autorizzate dal learning gate',
          );
        }
      }

      // Se il learning corregge la probabilità sotto la soglia richiesta,
      // non possiamo mantenere la selezione nella schedina finale.
      validCandidates.removeWhere(
        (item) => !_acceptsMarketProbability(item.probability),
      );
      _combinationQuotedCount = validCandidates.length;
      if (validCandidates.isEmpty) {
        await _enrichUnquotedPreviewWithDiego();
        if (!mounted) return;
        setState(() {
          _results.clear();
          _systemResults.clear();
          _loading = false;
          _checkingOdds = false;
          _errorMessage = quoteProviderUnavailable
              ? 'Il fornitore quote è temporaneamente limitato o non '
                  'raggiungibile. Le partite e le previsioni sportive '
                  'sono presenti, ma le quote reali non possono essere '
                  'verificate adesso. Riprova dopo il ripristino del servizio.'
              : _selectedMarket != 'COMBO CHANCE' &&
                  bookmakerQuotedFixtures.isEmpty
              ? 'Il feed non restituisce quote bookmaker per queste partite. '
                  'Le previsioni sportive sono distinte dalle schedine: '
                  'nessuna quota viene inventata.'
              : _minimumMarketProbability == 0
                  ? 'Nessuna selezione giocabile supera insieme i controlli '
                      'Auditor e la quota reale superiore a 1,20.'
                  : 'Nessuna selezione giocabile supera insieme la '
                      'probabilità di mercato minima del '
                      '$_minimumMarketProbability%, i controlli Auditor '
                      'e la quota reale superiore a 1,20.';
        });
        return;
      }

      // Auditor finale di fattibilità: SmartBet ha già deciso tutto.
      //
      // In modalità SISTEMA conserviamo un pool più ampio:
      // _topCount è il numero di eventi PER combinazione, non
      // il numero massimo di candidate utilizzabili dal sistema.
      final auditTargetCount = _outputMode == _CombinationOutputMode.system
          ? oddsTargetCount
          : _topCount;

      if (_selectedMarket != 'COMBO CHANCE' && validCandidates.isNotEmpty) {
        final checked = <_CombinationCandidate>[];
        var actuallyRejected = 0;
        const feasibilityBatchSize = 3;

        for (
          var start = 0;
          start < validCandidates.length && checked.length < auditTargetCount;
          start += feasibilityBatchSize
        ) {
          final end = math.min(
            start + feasibilityBatchSize,
            validCandidates.length,
          );
          final batch = validCandidates.sublist(start, end);

          final auditedBatch = await Future.wait(
            batch.map((item) async {
              final audit = SmartBetLocalAuditor.evaluate(
                analysis: item.analysis,
                market: item.market,
                probability: item.probability,
                odd: item.odd ?? 0.0,
              );

              if (audit.isBlocked || audit.blocksMarket(item.market)) {
                return null;
              }

              return _CombinationCandidate(
                match: item.match,
                analysis: item.analysis,
                market: item.market,
                probability: item.probability,
                originalProbability: item.originalProbability,
                odd: item.odd,
                bookmaker: item.bookmaker,
                auditorStatus: audit.isDoubt ? 'CON RISERVA' : 'CONFERMATA',
                familyOptions: item.familyOptions,
                highHandicapAlternative: item.highHandicapAlternative,
              );
            }),
          );

          actuallyRejected += auditedBatch.where((item) => item == null).length;
          checked.addAll(auditedBatch.whereType<_CombinationCandidate>());
        }

        // Conta solo le selezioni realmente auditate e bloccate, non quelle
        // rimaste inesaminate dopo avere raggiunto il numero richiesto.
        _combinationAuditRejected = actuallyRejected;
        validCandidates
          ..clear()
          ..addAll(checked.take(auditTargetCount));
      } else if (validCandidates.length > auditTargetCount) {
        validCandidates.removeRange(auditTargetCount, validCandidates.length);
      }

      // ============================================================
      // P5B — SISTEMA GOALVDLINE REALE
      // ============================================================

      if (_outputMode == _CombinationOutputMode.system) {
        final system = _buildCombinationSystemShadow(validCandidates);

        if (system.isEmpty) {
          if (!mounted) {
            return;
          }

          setState(() {
            _systemResults.clear();
            _selectedSystemIndex = 0;
            _results.clear();

            _checkingOdds = false;
            _loading = false;

            _errorMessage =
                'Sistema non creato: sono state trovate '
                '${validCandidates.length} selezioni valide '
                'per $_selectedMarketLabel, ma ne servono almeno '
                '$_topCount per ogni combinazione.';
          });

          return;
        }

        // Diego viene eseguito una sola volta per ogni vera selezione
        // fixture + mercato, anche se compare in più combinazioni.
        final uniqueSelections = <String, _CombinationCandidate>{};

        for (final coupon in system) {
          for (final item in coupon.picks) {
            uniqueSelections.putIfAbsent(_systemCandidateKey(item), () => item);
          }
        }

        debugPrint('');
        debugPrint(
          'COMBINATIONS SYSTEM — DIEGO DEDUP | '
          '${system.length} combinazioni | '
          '${uniqueSelections.length} selezioni uniche',
        );

        final enrichedByKey = <String, _CombinationCandidate>{};

        for (final entry in uniqueSelections.entries) {
          final item = entry.value;

          final dual = await _dualEngineService.attachDiego(
            match: item.match,
            smartBet: item.analysis,
            smartBetMarket: item.market,
            smartBetProbability: item.probability,
            smartBetOdd: item.odd,
          );

          enrichedByKey[entry.key] = item.withDualAnalysis(dual);
        }

        final enrichedSystem = system
            .map((coupon) {
              return _CombinationSystemShadow(
                name: coupon.name,
                picks: coupon.picks
                    .map((item) {
                      return enrichedByKey[_systemCandidateKey(item)] ?? item;
                    })
                    .toList(growable: false),
              );
            })
            .toList(growable: false);

        for (final item in enrichedByKey.values) {
          try {
            await SmartBetAnalysisRegistrationService().registerSelection(
              match: item.match,
              smartBet: item.analysis,
              source: SmartBetAnalysisSource.combinations,
              smartBetMarket: item.market,
              smartBetProbabilityPercent:
                  item.originalProbability ?? item.probability,
              smartBetOdd: item.odd,
              smartBetBookmaker: item.bookmaker,
              smartBetDisplayedPercent: item.probability,
              dualAnalysis: item.dualAnalysis,
            );
          } catch (e) {
            debugPrint(
              'COMBINATIONS HISTORY ERROR '
              '${item.match.fixtureId}|${item.market}: $e',
            );
          }
        }

        if (!mounted) {
          return;
        }

        final initialPicks = enrichedSystem.isEmpty
            ? <_CombinationCandidate>[]
            : enrichedSystem.first.picks;

        setState(() {
          _systemResults
            ..clear()
            ..addAll(enrichedSystem);

          _selectedSystemIndex = 0;

          _results
            ..clear()
            ..addAll(initialPicks);

          _checkingOdds = false;
          _loading = false;
        });

        return;
      }

      // ============================================================
      // MODALITÀ SINGOLA — comportamento precedente invariato
      // ============================================================

      final enrichedCandidates = <_CombinationCandidate>[];

      for (final item in validCandidates) {
        final dual = await _dualEngineService.attachDiego(
          match: item.match,
          smartBet: item.analysis,
          smartBetMarket: item.market,
          smartBetProbability: item.probability,
          smartBetOdd: item.odd,
        );

        enrichedCandidates.add(item.withDualAnalysis(dual));
      }

      for (final item in enrichedCandidates) {
        try {
          await SmartBetAnalysisRegistrationService().registerSelection(
            match: item.match,
            smartBet: item.analysis,
            source: SmartBetAnalysisSource.combinations,
            smartBetMarket: item.market,
            smartBetProbabilityPercent:
                item.originalProbability ?? item.probability,
            smartBetOdd: item.odd,
            smartBetBookmaker: item.bookmaker,
            smartBetDisplayedPercent: item.probability,
            dualAnalysis: item.dualAnalysis,
          );
        } catch (e) {
          debugPrint(
            'COMBINATIONS HISTORY ERROR '
            '${item.match.fixtureId}|${item.market}: $e',
          );
        }
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _systemResults.clear();
        _selectedSystemIndex = 0;

        _results
          ..clear()
          ..addAll(enrichedCandidates);

        _checkingOdds = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _checkingOdds = false;
        _loading = false;
        _errorMessage = _friendlyErrorMessage(e);
      });
    }
  }

  // ============================================================
  // ERRORI
  // ============================================================

  String _friendlyErrorMessage(Object? error) {
    final raw = error?.toString().toLowerCase() ?? '';

    if (raw.contains('failed host lookup') ||
        raw.contains('socketexception') ||
        raw.contains('network is unreachable') ||
        raw.contains('connection refused') ||
        raw.contains('connection reset') ||
        raw.contains('no route to host')) {
      return 'Impossibile collegarsi al servizio dati. '
          'Controlla la connessione internet e riprova.';
    }

    if (raw.contains('timeout') || raw.contains('timed out')) {
      return 'Il servizio sta impiegando troppo tempo '
          'a rispondere. Riprova tra qualche istante.';
    }

    if (raw.contains('429') ||
        raw.contains('too many requests') ||
        raw.contains('rate limit')) {
      return 'Il servizio dati è temporaneamente '
          'occupato. Attendi qualche istante e riprova.';
    }

    return 'Si è verificato un problema durante '
        'la ricerca. Riprova tra poco.';
  }

  // ============================================================
  // ANALISI AVANZATA
  // ============================================================

  // ============================================================
  // FORMAT
  // ============================================================

  String _formatDate(String date) {
    if (date.isEmpty) {
      return '';
    }

    try {
      final parsed = DateTime.parse(date).toLocal();

      final hour = parsed.hour.toString().padLeft(2, '0');
      final minute = parsed.minute.toString().padLeft(2, '0');

      return '$hour:$minute';
    } catch (_) {
      return '';
    }
  }

  Color _scoreColor(int score) {
    if (score >= 75) {
      return Colors.greenAccent;
    }

    if (score >= 60) {
      return Colors.orangeAccent;
    }

    return Colors.white54;
  }

  // ============================================================
  // SELECTORS
  // ============================================================
  Future<void> _openCompetitionFilter() async {
    try {
      final allMatches = await _loadMatchesForSelectedPeriod();

      final catalogFuture = _competitionCatalog.load()
          .catchError((Object error) {
            debugPrint('COMBINAZIONI CATALOGO: $error');
            return <FootballCompetitionCatalogEntry>[];
          });
      final available = _eligibleFixtures(
        allMatches,
        selectedCompetitionKeys: const <String>{},
      );
      final catalog = await catalogFuture;
      if (!mounted) return;

      final selected = await CompetitionFilterSheet.show(
        context: context,
        matches: available,
        catalog: catalog,
        selectedKeys: _selectedCompetitionKeys,
      );

      if (selected == null || !mounted) return;

      setState(() {
        _catalogByKey = {for (final item in catalog) item.selectionKey: item};
        _periodAvailableFixtureCount = available.length;
        _selectedAvailableFixtureCount = _eligibleFixtures(
          available,
          selectedCompetitionKeys: selected,
        ).length;
        _selectedCompetitionKeys
          ..clear()
          ..addAll(selected);
        _results.clear();
        _xPremiumSelectedMatches.clear();
        _xPremiumResults.clear();
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossibile caricare i campionati disponibili.'),
        ),
      );
    }
  }

  Widget _periodSelector() {
    Widget chip(_CombinationPeriod period, String label) {
      final selected = _period == period;

      return ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
        onSelected: _loading
            ? null
            : (_) async {
                if (period == _CombinationPeriod.custom) {
                  await _selectCustomPeriod();
                  return;
                }

                setState(() {
                  _period = period;

                  _selectedCompetitionKeys.clear();
                  _periodAvailableFixtureCount = null;
                  _selectedAvailableFixtureCount = null;
                  _expandedComboFixtures.clear();
                  _results.clear();
                  _xPremiumSelectedMatches.clear();
                  _xPremiumResults.clear();

                  _errorMessage = null;
                  _processed = 0;
                  _total = 0;
                  _errors = 0;
                });
              },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PERIODO PARTITE',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_CombinationPeriod.today, 'OGGI'),
            chip(_CombinationPeriod.next2Days, '2 GIORNI'),
            chip(_CombinationPeriod.next3Days, '3 GIORNI'),
            chip(_CombinationPeriod.custom, 'PERSONALIZZATO'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Periodo selezionato: '
          '$_periodLabel',
          style: const TextStyle(
            color: Color(0xFF00C853),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _competitionSelector() {
    final all = _selectedCompetitionKeys.isEmpty;

    final leagues =
        _selectedCompetitionKeys
            .map((key) {
              final parts = key.split('|||');
              return parts.length > 1 ? parts.last.trim() : (_catalogByKey[key]?.name ?? key.trim());
            })
            .where((name) => name.isNotEmpty)
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final summary = all
        ? 'Nessun filtro: la ricerca usa tutti i campionati disponibili.'
        : leagues.length <= 3
        ? leagues.join(' • ')
        : '${leagues.take(3).join(' • ')} • +${leagues.length - 3}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'CAMPIONATI',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          all
              ? 'Tutti i campionati'
              : '${leagues.length} campionati selezionati',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          summary,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
            height: 1.35,
          ),
        ),
        if (_selectedAvailableFixtureCount != null &&
            _periodAvailableFixtureCount != null) ...[
          const SizedBox(height: 6),
          Text(
            'Partite candidate: $_selectedAvailableFixtureCount '
            'su $_periodAvailableFixtureCount nel periodo',
            key: const Key('combinations-selected-fixture-count'),
            style: const TextStyle(
              color: Colors.greenAccent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _loading ? null : _openCompetitionFilter,
            icon: const Icon(Icons.tune),
            label: Text(
              all ? 'SCEGLI CAMPIONATI' : 'MODIFICA CAMPIONATI',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF00C853),
              side: const BorderSide(color: Color(0xFF00C853)),
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ),
      ],
    );
  }

  // P19I — gestione comune dei chip: stessa logica preesistente,
  // indipendente dalla nuova disposizione grafica a categorie.
  void _toggleMarketSelection(String market) {
    if (_loading || _checkingOdds) return;

    final selected = _selectedMarkets.contains(market);
    final isComboChance = market == 'COMBO CHANCE';
    final isSpecial = GoalVdLineExtraMarketsService.isExtraMarket(market);

    // Special markets are selectable one at a time, in a protected
    // observation workflow that never masquerades as a bookable coupon.
    if (isSpecial || _isSpecialSelected) {
      setState(() {
        _allExtraMarketFamily = null;
        _allExtraGroupId = null;
        _xPremiumEnabled = false;
        _multiMarketRankingEnabled = false;
        if (selected) {
          _selectedMarkets.clear();
        } else {
          _selectedMarkets
            ..clear()
            ..add(market);
        }
        _selectedMarket =
            _selectedMarkets.isEmpty ? '' : _selectedMarkets.last;
        _results.clear();
        _sportsOnlyPreview.clear();
        _specialMarketObservations.clear();
        _systemResults.clear();
        _combinationRankingCache.clear();
        _selectedSystemIndex = 0;
        _errorMessage = null;
      });
      return;
    }

    if (!selected &&
        !isComboChance &&
        !_selectedMarkets.contains('COMBO CHANCE') &&
        _selectedMarkets.length >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Puoi scegliere massimo 3 mercati.')),
      );
      return;
    }

    setState(() {
      // P19J — consenti deselezione completa (anche della sola X).
      if (selected) {
        _selectedMarkets.remove(market);
      } else if (isComboChance) {
        _selectedMarkets
          ..clear()
          ..add(market);
      } else if (_selectedMarkets.contains('COMBO CHANCE')) {
        _selectedMarkets
          ..clear()
          ..add(market);
      } else {
        _selectedMarkets.add(market);
      }

      _selectedMarket = _selectedMarkets.isEmpty ? '' : _selectedMarkets.last;
      _specialMarketObservations.clear();
      _results.clear();
      _combinationRankingCache.clear();
      _systemResults.clear();
      _selectedSystemIndex = 0;
      _errorMessage = null;
    });
  }

  // The all-family choice is exclusive with single-market mode and
  // ordinary coupons. It represents ONE observational search, not 12 bets.
  void _toggleAllExtraMarkets(GoalVdLineExtraMarketFamily family, {String? groupId}) {
    if (_loading || _checkingOdds) return;
    setState(() {
      if (GoalVdLineExtraMarketGroups.marketsFor(family, groupId: groupId).isEmpty) return;
      final same = _allExtraMarketFamily == family && _allExtraGroupId == groupId;
      _allExtraMarketFamily = same ? null : family;
      _allExtraGroupId = same ? null : groupId;
      _selectedMarkets.clear();
      _selectedMarket = '';
      _xPremiumEnabled = false;
      _multiMarketRankingEnabled = false;
      _results.clear();
      _sportsOnlyPreview.clear();
      _specialMarketObservations.clear();
      _systemResults.clear();
      _combinationRankingCache.clear();
      _selectedSystemIndex = 0;
      _errorMessage = null;
    });
  }

  String _marketDisplayName(String market) {
    switch (market) {
      case 'DRAW NO BET':
        return 'Vittoria o rimborso';
      case 'COMBO CHANCE':
        return 'Combo avanzate · simulazione';
      case 'COMBO AVANZATE':
        return 'Combo avanzate';
      case 'MERCATI OPPURE':
        return 'Mercati OPPURE (OR)';
      case 'HANDICAP EUROPEO':
        return 'Handicap europeo';
      case 'HANDICAP ASIATICO':
        return 'Handicap asiatico';
      case 'CASA SEGNA':
        return 'Casa segna';
      case 'OSPITE SEGNA':
        return 'Ospite segna';
      case 'NO GOAL':
        return 'No Goal';
      case '1T 1':
        return '1° tempo: 1';
      case '1T X':
        return '1° tempo: X';
      case '1T 2':
        return '1° tempo: 2';
      case '2T 1':
        return '2° tempo: 1';
      case '2T X':
        return '2° tempo: X';
      case '2T 2':
        return '2° tempo: 2';
      default:
        return GoalVdLineExtraMarketGroups.displayName(market);
    }
  }

  Widget _extraSubgroupTile(GoalVdLineExtraMarketFamily family,
      GoalVdLineExtraMarketGroup group) {
    final expanded = _expandedExtraGroupId == group.id;
    final allSelected = _allExtraMarketFamily == family && _allExtraGroupId == group.id;
    final selected = allSelected || group.markets.any(_selectedMarkets.contains);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: selected ? const Color(0xFF00C853) : Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.transparent,
            child: ListTile(
            key: Key('b83-group-${group.id}'),
            dense: true,
            title: Text(group.title, style: const TextStyle(fontSize: 12)),
            subtitle: Text('${group.markets.length} mercati${selected ? ' · selezionato' : ''}',
                style: const TextStyle(fontSize: 10)),
            trailing: Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down),
            onTap: () => setState(() => _expandedExtraGroupId = expanded ? null : group.id),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: Key('b83-all-${group.id}'),
                    label: const Text('Analizza tutti del gruppo'),
                    selected: allSelected,
                    onSelected: (_loading || _checkingOdds) ? null
                        : (_) => _toggleAllExtraMarkets(family, groupId: group.id),
                  ),
                  for (final market in group.markets)
                    ChoiceChip(
                      key: Key('b83-market-$market'),
                      label: Text(_marketDisplayName(market)),
                      selected: _selectedMarkets.contains(market),
                      onSelected: (_loading || _checkingOdds) ? null
                          : (_) => _toggleMarketSelection(market),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _marketGroupTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<String> markets,
  }) {
    final extraFamily = _extraFamilyGroups[title];
    final subgroups = extraFamily == null ? const <GoalVdLineExtraMarketGroup>[]
        : GoalVdLineExtraMarketGroups.groups(extraFamily);
    final expanded = _expandedMarketGroup == title;
    final selectedCount = markets
        .where((market) => _selectedMarkets.contains(market) ||
            (market == 'COMBO AVANZATE' &&
                _selectedMarkets.contains('COMBO CHANCE')))
        .length;

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: expanded ? const Color(0xFF00C853) : Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () {
              setState(() {
                _expandedMarketGroup = expanded ? null : title;
                _expandedExtraGroupId = null;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: const Color(0xFF00C853)),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 10,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selectedCount > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00C853).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '$selectedCount',
                        style: const TextStyle(
                          color: Color(0xFF00C853),
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: Colors.white54,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1, color: Colors.white10),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (extraFamily != null) ...[
                    ChoiceChip(
                      key: Key('b81-all-${extraFamily.name}'),
                      label: const Text('Analizza tutti i mercati'),
                      selected: (_allExtraMarketFamily == extraFamily && _allExtraGroupId == null),
                      showCheckmark: false,
                      onSelected: (_loading || _checkingOdds)
                          ? null
                          : (_) => _toggleAllExtraMarkets(extraFamily),
                      selectedColor: const Color(0xFF00C853),
                      backgroundColor: const Color(0xFF111827),
                      side: BorderSide(
                        color: (_allExtraMarketFamily == extraFamily && _allExtraGroupId == null)
                            ? const Color(0xFF00C853) : Colors.white24,
                      ),
                      labelStyle: TextStyle(
                        color: (_allExtraMarketFamily == extraFamily && _allExtraGroupId == null)
                            ? Colors.black87 : Colors.white70,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Confronta tutte le linee disponibili oppure '
                      'seleziona un singolo mercato qui sotto. '
                      'Risultati solo osservativi, non giocabili.',
                      style: TextStyle(
                        color: Colors.white54, fontSize: 10),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (subgroups.isNotEmpty && extraFamily != null)
                    for (final group in subgroups)
                      _extraSubgroupTile(extraFamily, group)
                  else Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: markets.map((market) {
                      // Un solo chip Combo avanzate per le due modalità.
                      final isComboChance = market == 'COMBO AVANZATE' &&
                          _selectedMarkets.contains('COMBO CHANCE');
                      final selected = _selectedMarkets.contains(market) ||
                          isComboChance;
                      return ChoiceChip(
                        label: Text(_marketDisplayName(market)),
                        selected: selected,
                        showCheckmark: false,
                        onSelected: (_loading || _checkingOdds)
                            ? null
                            : (_) => _toggleMarketSelection(
                                isComboChance ? 'COMBO CHANCE' : market,
                              ),
                        selectedColor: isComboChance
                            ? Colors.orangeAccent
                            : const Color(0xFF00C853),
                        backgroundColor: const Color(0xFF111827),
                        side: BorderSide(
                          color: selected
                              ? (isComboChance
                                    ? Colors.orangeAccent
                                    : const Color(0xFF00C853))
                              : Colors.white24,
                        ),
                        labelStyle: TextStyle(
                          color: selected ? Colors.black87 : Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      );
                    }).toList(),
                  ),
                  if (title == 'Risultato partita') ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Vittoria o rimborso (DNB): se finisce in pareggio, '
                      'la puntata viene restituita.',
                      style: TextStyle(color: Colors.white54, fontSize: 10),
                    ),
                  ],
                  if (title == 'Handicap') ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Handicap asiatico: disponibili solo linee a mezzo gol, '
                      'senza rimborsi parziali.',
                      style: TextStyle(color: Colors.white54, fontSize: 10),
                    ),
                  ],
                  if (title == 'Combinazioni avanzate') ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Combo avanzate: scegli se cercare mercati combinati '
                      'con quote oppure esplorare solo le stime statistiche.',
                      style: TextStyle(color: Colors.white54, fontSize: 10),
                    ),
                    if (_selectedMarkets.contains('COMBO AVANZATE') ||
                        _selectedMarkets.contains('COMBO CHANCE')) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            key: const Key('combo-with-odds-mode'),
                            label: const Text('Con quote'),
                            selected: _selectedMarkets.contains('COMBO AVANZATE'),
                            onSelected: (_loading || _checkingOdds)
                                ? null
                                : (selected) {
                                    if (!selected) return;
                                    if (_selectedMarkets.contains('COMBO CHANCE')) {
                                      _toggleMarketSelection('COMBO AVANZATE');
                                    }
                                  },
                          ),
                          ChoiceChip(
                            key: const Key('combo-statistical-mode'),
                            label: const Text('Solo simulazione'),
                            selected: _selectedMarkets.contains('COMBO CHANCE'),
                            onSelected: (_loading || _checkingOdds)
                                ? null
                                : (selected) {
                                    if (selected &&
                                        !_selectedMarkets.contains('COMBO CHANCE')) {
                                      _toggleMarketSelection('COMBO CHANCE');
                                    }
                                  },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _selectedMarkets.contains('COMBO CHANCE')
                            ? 'Solo simulazione: probabilità congiunte '
                              'calcolate dal modello, senza quota e non giocabili.'
                            : 'Con quote: cerca mercati combinati nel feed, '
                              'con controlli di probabilità e Auditor. '
                              'Verificare sempre il palinsesto del bookmaker.',
                        style: const TextStyle(
                          color: Colors.white60, fontSize: 10,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }


  // B80: new selectable observational families live under one compact
  // «Altri» menu instead of four additional top-level categories.
  Widget _otherMarketsGroup() {
    final extraFamilies = [
      ...GoalVdLineExtraMarketsService.firstHalfMarkets,
      ...GoalVdLineExtraMarketsService.secondHalfMarkets,
      ...GoalVdLineExtraGoalCatalog.multigol,
      ...GoalVdLineExtraGoalCatalog.comboTempi,
      ...GoalVdLineExtraGoalCatalog.specialGoals,
    ];
    final selectedCount = extraFamilies
        .where(_selectedMarkets.contains)
        .length + (_allExtraMarketFamily == null ? 0 : 1);
    return Container(
      key: const Key('b80-altri-market-menu'),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white12),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(
            horizontal: 13, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.more_horiz, color: Color(0xFF00C853)),
          title: const Text(
            'Altri',
            style: TextStyle(
              color: Colors.white, fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(
            _allExtraMarketFamily != null
                ? 'Tutti i mercati · solo osservazione'
                : selectedCount > 0
                    ? '$selectedCount mercato selezionato · solo osservazione'
                    : '1°/2° tempo · Multigol · Combo · Speciali Gol',
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
          children: [
            _marketGroupTile(
              title: 'Risultato 1° tempo',
              subtitle: '1 / X / 2 · simulazioni non calibrate',
              icon: Icons.timer_outlined,
              markets: _marketGroups['Risultato 1° tempo']!,
            ),
            _marketGroupTile(
              title: 'Risultato 2° tempo',
              subtitle: '1 / X / 2 · simulazioni non calibrate',
              icon: Icons.av_timer_outlined,
              markets: _marketGroups['Risultato 2° tempo']!,
            ),
            _marketGroupTile(
              title: 'Multigol speciali',
              subtitle: '1T / 2T / Casa / Ospite · scenari non calibrati',
              icon: Icons.sports_soccer,
              markets: _marketGroups['Multigol speciali']!,
            ),
            _marketGroupTile(
              title: 'Combo Tempi/Finale',
              subtitle: 'Parziale/Finale · DC · Over/Under',
              icon: Icons.layers_outlined,
              markets: _marketGroups['Combo Tempi/Finale']!,
            ),
            _marketGroupTile(
              title: 'Speciali Gol',
              subtitle: 'Rete inviolata · Primo gol · Fasce temporali',
              icon: Icons.flag_outlined,
              markets: _marketGroups['Speciali Gol']!,
            ),
            OutlinedButton.icon(
              key: const Key('b82-extra-history'),
              onPressed: _loading ? null : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const GoalVdLineExtraHistoryScreen(),
                ),
              ),
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('Storico mercati sperimentali'),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: Text(
                'Nuovi mercati selezionabili per consultazione. '
                'Non entrano nelle schedine finché non sono verificati '
                'storico, probabilità e quote effettive.',
                style: TextStyle(
                  color: Colors.orangeAccent, fontSize: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _marketSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Scegli fino a 3 mercati. GoalVdLine confronta le probabilità '
          'sportive e verifica le quote solo dopo l’analisi.',
          style: TextStyle(color: Colors.white60, fontSize: 11, height: 1.35),
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            const Expanded(
              child: Text(
                'MERCATI SELEZIONATI',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            Text(
              _allExtraMarketFamily != null
                  ? 'TUTTI · OSSERVAZIONE'
                  : '${_selectedMarkets.length}/3',
              style: const TextStyle(
                color: Color(0xFF00C853),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            if (_allExtraMarketFamily != null)
              InputChip(
                key: const Key('b81-all-active'),
                label: Text(_selectedMarketLabel),
                onDeleted: _loading
                    ? null : () => _toggleAllExtraMarkets(
                        _allExtraMarketFamily!, groupId: _allExtraGroupId),
                deleteIcon: const Icon(Icons.close, size: 15),
                backgroundColor: const Color(0xFF173F32),
                side: const BorderSide(color: Color(0xFF00C853)),
                labelStyle: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11),
              ),
            ..._selectedMarkets.map((market) {
            return InputChip(
              label: Text(_marketDisplayName(market)),
              onDeleted: (_loading || _checkingOdds)
                  ? null
                  : () => _toggleMarketSelection(market),
              deleteIcon: const Icon(Icons.close, size: 15),
              backgroundColor: const Color(0xFF173F32),
              side: const BorderSide(color: Color(0xFF00C853)),
              labelStyle: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            );
          }),
          ],
        ),
        if (_selectedMarkets.isEmpty && !_isSpecialSelected) ...[
          const SizedBox(height: 8),
          const Text(
            'Nessun mercato selezionato. Scegline almeno uno per cercare.',
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
        const SizedBox(height: 14),
        _marketGroupTile(
          title: 'Risultato partita',
          subtitle: '1, X, 2, doppia chance, vittoria o rimborso',
          icon: Icons.emoji_events_outlined,
          markets: _marketGroups['Risultato partita']!,
        ),
        _marketGroupTile(
          title: 'Gol e Over/Under',
          subtitle: 'Gol delle squadre, Over/Under e Multigol',
          icon: Icons.sports_soccer_outlined,
          markets: _marketGroups['Gol e Over/Under']!,
        ),
        _marketGroupTile(
          title: 'Combinazioni avanzate',
          subtitle: 'Combo Chance e mercati combinati',
          icon: Icons.layers_outlined,
          markets: _marketGroups['Combinazioni avanzate']!,
        ),
        _marketGroupTile(
          title: 'Handicap',
          subtitle: 'Europeo e asiatico',
          icon: Icons.tune_outlined,
          markets: _marketGroups['Handicap']!,
        ),
        _otherMarketsGroup(),

      ],
    );
  }

  Future<void> _showExtraQuoteEvidence(_SpecialMarketObservation item) async {
    if (_extraQuoteLookupRunning || _loading || _checkingOdds) return;
    final kickoff = DateTime.tryParse(item.match.date);
    if (kickoff == null || !DateTime.now().isBefore(kickoff)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Partita non più pre-match o data non verificabile.'),
      ));
      return;
    }
    setState(() => _extraQuoteLookupRunning = true);
    final service = OddsService();
    try {
      final result = await service.getFixtureMarketOdds(
        fixtureId: item.match.fixtureId,
        italianBookmakerOnly: _italyScheduleOnly,
      );
      if (!mounted || !_specialMarketObservations.contains(item) ||
          !_isSpecialSelected) return;
      final markets = item.estimates.map((e) => e.market).toSet();
      final now = DateTime.now();
      final evidence = result?.extraQuoteEvidence.where((q) =>
          q.fixtureId == item.match.fixtureId && markets.contains(q.market) &&
          q.isCurrent(now, kickoff)).toList() ?? [];
      final diagnosis = service.diagnosticFor(
        fixtureId: item.match.fixtureId, italianBookmakerOnly: _italyScheduleOnly,
      );
      final unavailable = diagnosis?.status == OddsLookupStatus.quotaOrRateLimit ||
          diagnosis?.status == OddsLookupStatus.providerCooldownActive;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Quote del feed · sola consultazione'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${item.match.homeTeam} - ${item.match.awayTeam}'),
                  const SizedBox(height: 8),
                  const Text('Solo corrispondenze esplicite, aggiornate '
                      'nell’ultima ora. Non confermano disponibilità sul sito '
                      'italiano né validità della stima AI.'),
                  if (evidence.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(unavailable
                          ? 'Limite richieste del provider: verifica non completata.'
                          : 'Nessuna quota recente verificabile per i mercati selezionati.'),
                    ),
                  for (final quote in evidence.take(60))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_marketDisplayName(quote.market)),
                      subtitle: Text('${quote.bookmaker} · '
                          '${quote.updatedAt.toUtc().toIso8601String()} UTC'),
                      trailing: Text(quote.odd.toStringAsFixed(2)),
                    ),
                  if (evidence.length > 60)
                    Text('Mostrate 60 di ${evidence.length} righe.'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context),
              child: const Text('Chiudi')),
          ],
        ),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Verifica del feed non riuscita.'),
      ));
    } finally {
      service.dispose();
      if (mounted) setState(() => _extraQuoteLookupRunning = false);
    }
  }

  int _compareObservationPresentation(
    _SpecialMarketObservation a, _SpecialMarketObservation b,
  ) {
    final x = a.match;
    final y = b.match;
    final country = GoalVdLineCompetitionOrder.compareCountries(
      GoalVdLineCompetitionOrder.displayCountry(x.country, x.league),
      GoalVdLineCompetitionOrder.displayCountry(y.country, y.league),
    );
    if (country != 0) return country;
    final league = GoalVdLineCompetitionOrder.compareLeagues(x.league, y.league);
    if (league != 0) return league;
    final time = GoalVdLineCompetitionOrder.compareTimes(x.date, y.date);
    return time != 0 ? time : x.fixtureId.compareTo(y.fixtureId);
  }

  String _shadowHalfLabel(_SpecialMarketObservation item, String market) {
    for (final estimate in item.shadowEstimates) {
      if (estimate.market != market) continue;
      final probability = estimate.probabilityPercent;
      return probability == null ? 'Modello campionato: N/D'
          : 'Modello campionato: ${probability.toStringAsFixed(1)}%*';
    }
    return 'Modello campionato: N/D (campione insufficiente)';
  }

  String _teamHalfLabel(_SpecialMarketObservation item, String market) {
    for (final estimate in item.teamEstimates) {
      if (estimate.market != market) continue;
      final probability = estimate.probabilityPercent;
      return probability == null ? 'Modello squadre: N/D'
          : 'Modello squadre: ${probability.toStringAsFixed(1)}%*';
    }
    return 'Modello squadre: N/D (campione insufficiente)';
  }

  String _cachedObservationQuote(MatchModel match, String market) {
    final now = DateTime.now();
    final kickoff = DateTime.tryParse(match.date);
    if (kickoff == null || !now.isBefore(kickoff)) return 'Quota non verificabile (non pre-match)';
    final cached = OddsService.peekCachedFixtureOdds(
      fixtureId: match.fixtureId,
      italianBookmakerOnly: _italyScheduleOnly,
      now: now,
    );
    final evidence = cached?.extraQuoteEvidence.where((q) =>
        q.fixtureId == match.fixtureId && q.market == market &&
        q.isCurrent(now, kickoff));
    if (cached == null) return 'Quota non consultata o cache scaduta';
    if (evidence == null || evidence.isEmpty) return 'Nessuna quota recente nel feed';
    final quote = evidence.first;
    final age = now.difference(quote.updatedAt).inMinutes;
    return 'Quota ${quote.odd.toStringAsFixed(2)} · ${quote.bookmaker} · ${age} min fa';
  }

  Widget _saveObservation(MatchModel match, GoalVdLineExtraMarketEstimate estimate,
      {bool compact = false}) {
    final p = estimate.probabilityPercent;
    if (p == null || !p.isFinite || p < 0 || p > 100 || !_isUpcoming(match)) {
      return const SizedBox.shrink();
    }
    return AddToPersonalCouponButton(
      fixtureId: match.fixtureId.toString(),
      match: '${match.homeTeam} - ${match.awayTeam}',
      country: match.country, league: match.league,
      kickoffAt: DateTime.tryParse(match.date),
      market: estimate.market,
      source: 'Combinazioni AI · Sperimentale (non calibrata)',
      probability: p, compact: compact,
      experimental: true,
    );
  }

  String _observationKickoffLabel(MatchModel match) {
    final date = DateTime.tryParse(match.date)?.toLocal();
    if (date == null) return 'Orario N/D';
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)} · ${two(date.hour)}:${two(date.minute)}';
  }

  Widget _specialObservationResults() {
    if (_loading || !_isSpecialSelected ||
        _observationScope != _currentObservationScope ||
        _specialMarketObservations.isEmpty) {
      return const SizedBox.shrink();
    }
    final displayed = _specialMarketObservations.toList()
      ..sort(_compareObservationPresentation);
    return Column(
      key: const Key('b79-special-market-observations'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          _allExtraMarketFamily == null
              ? 'MERCATO AGGIUNTIVO · SOLO OSSERVAZIONE'
              : 'CONFRONTO TUTTI I MERCATI · SOLO OSSERVAZIONE',
          style: const TextStyle(
            color: Colors.orangeAccent,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Stime sperimentali NON calibrate, solo osservazione. '
          'Quote del feed in cache, non confermate sul sito italiano. '
          'N/D se mancano dati o prezzi recenti. '
          'Ordine: area, campionato, orario; selezione per stima.',
          style: TextStyle(color: Colors.white60, fontSize: 11),
        ),
        const SizedBox(height: 9),
        for (final item in displayed)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.match.homeTeam} - ${item.match.awayTeam}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '${GoalVdLineCompetitionOrder.matchCompetitionLabel(item.match.country, item.match.league)}'
                  ' · ${_observationKickoffLabel(item.match)}',
                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                ),
                const SizedBox(height: 8),
                if (item.comparesAll)
                  Text(
                    item.probabilityPercent == null
                        ? 'Confronto senza graduatoria: DATI N/D'
                        : 'Stima più alta (non calibrata)',
                    key: const Key('b81-comparison-status'),
                    style: const TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 4),
                if (item.comparesAll && item.probabilityPercent == null)
                  const Text(
                    'Nessun mercato migliore: tutte le stime N/D.',
                    style: TextStyle(
                      color: Colors.white60, fontSize: 11),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(_marketDisplayName(item.leading.market),
                          style: const TextStyle(color: Color(0xFF9EE3CC))),
                      ),
                      Text(
                        item.probabilityPercent == null
                            ? 'DATI N/D'
                            : '${item.probabilityPercent!.toStringAsFixed(1)}%*',
                        style: const TextStyle(color: Colors.orangeAccent),
                      ),
                    ],
                  ),
                  if (item.leading.market.startsWith('1T ') ||
                      item.leading.market.startsWith('2T '))
                    ...[
                      Text(_shadowHalfLabel(item, item.leading.market),
                        style: const TextStyle(color: Colors.white70, fontSize: 10)),
                      Text(_teamHalfLabel(item, item.leading.market),
                        style: const TextStyle(color: Colors.white70, fontSize: 10)),
                    ],
                  Text(_cachedObservationQuote(item.match, item.leading.market),
                      style: const TextStyle(
                        color: Colors.white70, fontSize: 10)),
                  _saveObservation(item.match, item.leading),
                  if (!item.comparesAll)
                    ExpansionTile(
                      dense: true,
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Dettagli della stima',
                          style: TextStyle(fontSize: 11)),
                      children: [
                        if (item.shadowEstimates.isNotEmpty)
                          Text(item.shadowEstimates.first.evidence),
                        if (item.teamEstimates.isNotEmpty)
                          Text(item.teamEstimates.first.evidence),
                        Text(item.leading.evidence,
                            style: const TextStyle(
                              color: Colors.white60, fontSize: 10)),
                      ],
                    ),
                ],
                TextButton.icon(
                  onPressed: _extraQuoteLookupRunning ? null
                      : () => _showExtraQuoteEvidence(item),
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: Text(_extraQuoteLookupRunning
                      ? 'Verifica in corso…' : 'Consulta quote del feed'),
                ),
                if (item.comparesAll) ...[
                  if (item.shadowEstimates.isNotEmpty)
                    Text(item.shadowEstimates.first.evidence,
                      style: const TextStyle(color: Colors.white54, fontSize: 10)),
                  if (item.teamEstimates.isNotEmpty)
                    Text(item.teamEstimates.first.evidence,
                      style: const TextStyle(color: Colors.white54, fontSize: 10)),
                  const SizedBox(height: 7),
                  Theme(
                    data: Theme.of(context).copyWith(
                      dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: Key('b81-comparison-${item.match.fixtureId}'),
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(
                        'Tutti i ${item.estimates.length} mercati confrontati',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      dense: true,
                      children: [
                        for (final estimate in item.estimates)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_marketDisplayName(estimate.market),
                                      style: const TextStyle(
                                        color: Colors.white70, fontSize: 11)),
                                    Text(_cachedObservationQuote(item.match, estimate.market),
                                      style: const TextStyle(
                                        color: Colors.white54, fontSize: 10)),
                                    if (estimate.market.startsWith('1T ') ||
                                        estimate.market.startsWith('2T '))
                                      ...[
                                        Text(_shadowHalfLabel(item, estimate.market),
                                          style: const TextStyle(color: Colors.white70, fontSize: 10)),
                                        Text(_teamHalfLabel(item, estimate.market),
                                          style: const TextStyle(color: Colors.white70, fontSize: 10)),
                                      ],
                                    Text(estimate.evidence,
                                      style: const TextStyle(
                                        color: Colors.white54, fontSize: 10)),
                                  ],
                                )),
                                Text(
                                  estimate.probabilityPercent == null
                                      ? 'DATI N/D'
                                      : '${estimate.probabilityPercent!.toStringAsFixed(1)}%*',
                                  style: const TextStyle(
                                    color: Colors.orangeAccent, fontSize: 11),
                                ),
                                _saveObservation(item.match, estimate, compact: true),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        const Text(
          '*Stime non calibrate. Salvabili solo manualmente per verifica personale: '
          'l’affidabilità richiede esiti verificati, calibrazione '
          'e quote reali riferite al mercato esatto.',
          style: TextStyle(color: Colors.orangeAccent, fontSize: 10),
        ),
      ],
    );
  }

  int get _systemSharedCoreCount {
    if (_systemResults.isEmpty) {
      return 0;
    }

    final common = _systemResults.first.picks.map(_systemCandidateKey).toSet();

    for (final coupon in _systemResults.skip(1)) {
      common.retainAll(coupon.picks.map(_systemCandidateKey).toSet());
    }

    return common.length;
  }

  Widget _systemResultSelector() {
    if (_outputMode != _CombinationOutputMode.system ||
        _systemResults.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF00C853).withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SISTEMA $_systemRiskName',
            style: const TextStyle(
              color: Color(0xFF00C853),
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${_systemResults.length} combinazioni uniche • '
            '${_systemResults.first.picks.length} eventi • '
            '$_systemSharedCoreCount CORE condivise',
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 11,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(_systemResults.length, (index) {
                final selected = _selectedSystemIndex == index;

                return Padding(
                  padding: EdgeInsets.only(
                    right: index == _systemResults.length - 1 ? 0 : 7,
                  ),
                  child: ChoiceChip(
                    label: Text('COMB. ${index + 1}'),
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: const Color(0xFF00C853),
                    backgroundColor: const Color(0xFF111827),
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFF00C853)
                          : Colors.white12,
                    ),
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                    onSelected: (enabled) {
                      if (!enabled) return;

                      setState(() {
                        _selectedSystemIndex = index;

                        _results
                          ..clear()
                          ..addAll(_systemResults[index].picks);
                      });
                    },
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _outputModeSelector() {
    Widget chip(_CombinationOutputMode mode, String label) {
      final selected = _outputMode == mode;

      return ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
        ),
        onSelected: _loading
            ? null
            : (enabled) {
                if (!enabled) return;

                setState(() {
                  _outputMode = mode;
                  _results.clear();
                  _errorMessage = null;
                });
              },
      );
    }

    return Row(
      children: [
        Expanded(child: chip(_CombinationOutputMode.single, 'SINGOLA')),
        const SizedBox(width: 8),
        Expanded(child: chip(_CombinationOutputMode.system, 'SISTEMA')),
      ],
    );
  }

  Widget _systemControls() {
    if (_outputMode != _CombinationOutputMode.system) {
      return const SizedBox.shrink();
    }

    Widget riskChip(_CombinationSystemRisk risk, String label) {
      final selected = _systemRisk == risk;

      return ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
          fontSize: 10,
        ),
        onSelected: _loading
            ? null
            : (enabled) {
                if (!enabled) return;

                setState(() {
                  _systemRisk = risk;
                  _results.clear();
                  _errorMessage = null;
                });
              },
      );
    }

    Widget countChip(int count) {
      final selected = _systemCombinationCount == count;

      return ChoiceChip(
        label: Text('$count'),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
        ),
        onSelected: _loading
            ? null
            : (enabled) {
                if (!enabled) return;

                setState(() {
                  _systemCombinationCount = count;
                  _results.clear();
                  _errorMessage = null;
                });
              },
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SISTEMA GOALVDLINE',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'GoalVdLine cerca un pool più ampio del mercato scelto '
            'e costruisce combinazioni coordinate senza ripetere '
            'l’analisi delle stesse partite.',
            style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 14),
          const Text(
            'Numero combinazioni',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            children: [countChip(3), countChip(5), countChip(10)],
          ),
          const SizedBox(height: 14),
          const Text(
            'Profilo sistema',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              riskChip(_CombinationSystemRisk.prudent, 'PRUDENTE'),
              riskChip(_CombinationSystemRisk.balanced, 'EQUILIBRATO'),
              riskChip(_CombinationSystemRisk.aggressive, 'AGGRESSIVO'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _smartScoreSelector() {
    Widget chip(String label, int score) {
      final selected = _minimumSmartScore == score;

      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) {
          setState(() {
            _minimumSmartScore = score;
            _results.clear();
          });
        },
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        showCheckmark: false,
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('Qualsiasi score', 0),
          const SizedBox(width: 7),
          chip('≥55', 55),
          const SizedBox(width: 7),
          chip('≥60', 60),
          const SizedBox(width: 7),
          chip('≥65', 65),
        ],
      ),
    );
  }

  Widget _marketProbabilitySelector() {
    Widget chip(String label, int minimum) {
      final selected = _minimumMarketProbability == minimum;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() {
          _minimumMarketProbability = minimum;
          _results.clear();
          _systemResults.clear();
        }),
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        showCheckmark: false,
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('Qualsiasi (senza filtro)', 0),
          const SizedBox(width: 7),
          chip('≥50%', 50),
          const SizedBox(width: 7),
          chip('≥65%', 65),
          const SizedBox(width: 7),
          chip('≥75%', 75),
        ],
      ),
    );
  }

  // ============================================================
  // RESULT CARD
  // ============================================================

  String _familyDisplayName(String market) {
    switch (market) {
      case 'CASA SEGNA':
        return 'CASA ALMENO 1 GOL';
      case 'CASA 2+ GOL':
        return 'CASA ALMENO 2 GOL';
      case 'CASA 3+ GOL':
        return 'CASA ALMENO 3 GOL';
      case 'OSPITE SEGNA':
        return 'OSPITE ALMENO 1 GOL';
      case 'OSPITE 2+ GOL':
        return 'OSPITE ALMENO 2 GOL';
      case 'OSPITE 3+ GOL':
        return 'OSPITE ALMENO 3 GOL';
      default:
        return market;
    }
  }

  Widget _familyBreakdownSection(_CombinationCandidate item) {
    if ((!_multiMarketMode && !_isFamilyMarket(_selectedMarket)) ||
        item.familyOptions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: const Color(0xFF00C853).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome,
                color: Color(0xFF00C853),
                size: 16,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'SCELTA GOALVDLINE: ${_familyDisplayName(item.market)}',
                  style: const TextStyle(
                    color: Color(0xFF00C853),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'TUTTE LE PROBABILITÀ',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 7),
          ...item.familyOptions.map((option) {
            final selected = option.market == item.market;

            final quoteText = option.odd == null
                ? 'Quota n/d'
                : option.odd! <= _minimumOdd
                ? 'Quota ${option.odd!.toStringAsFixed(2)} • sotto minimo'
                : 'Quota ${option.odd!.toStringAsFixed(2)}';

            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF00C853).withValues(alpha: 0.10)
                    : Colors.white.withValues(alpha: 0.025),
                borderRadius: BorderRadius.circular(9),
                border: selected
                    ? Border.all(
                        color: const Color(0xFF00C853).withValues(alpha: 0.28),
                      )
                    : null,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 18,
                        child: selected
                            ? const Icon(
                                Icons.star,
                                size: 14,
                                color: Color(0xFF00C853),
                              )
                            : null,
                      ),
                      Expanded(
                        child: Text(
                          _familyDisplayName(option.market),
                          style: TextStyle(
                            color: selected ? Colors.white : Colors.white70,
                            fontSize: 11,
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${option.probability}%',
                        style: TextStyle(
                          color: selected
                              ? const Color(0xFF00C853)
                              : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const SizedBox(width: 18),
                      Expanded(
                        child: Text(
                          quoteText,
                          style: TextStyle(
                            color:
                                option.odd != null && option.odd! > _minimumOdd
                                ? Colors.white54
                                : Colors.orangeAccent,
                            fontSize: 9,
                          ),
                        ),
                      ),
                      if (option.bookmaker?.trim().isNotEmpty == true)
                        Flexible(
                          child: Text(
                            option.bookmaker!,
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white30,
                              fontSize: 9,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  List<Widget> _groupedResultWidgets() => [
    GoalVdLineCompetitionGroups<_CombinationCandidate>(
      namespace: 'combinations-classic',
      items: _results,
      countryOf: (item) => item.match.country,
      leagueOf: (item) => item.match.league,
      dateOf: (item) => item.match.date,
      // Il numero indica la posizione originale della classifica AI.
      itemBuilder: (_, item) => _resultCard(item, _results.indexOf(item) + 1),
    ),
  ];


  // B65 — unica esperienza Combinazioni + Ranking. Solo le famiglie
  // selezionate alimentano la simulazione: nessun mercato estraneo entra
  // nella graduatoria e nessuna quota viene dedotta dalle probabilita.
  String? _rankingFamilyForMarket(String market) {
    switch (market) {
      case '1':
      case 'X':
      case '2':
        return '1X2';
      case '1X':
      case 'X2':
      case '12':
        return 'DOPPIA CHANCE';
      case 'OVER':
      case 'UNDER':
      case 'GOAL':
      case 'MULTIGOL':
      case 'MERCATI OPPURE':
        return market;
      case 'NO GOAL':
        return 'GOAL';
      case 'CASA SEGNA':
      case 'OSPITE SEGNA':
        return 'SEGNA';
      default:
        return null;
    }
  }

  SmartBetRankedMultiMarketFixture? _rankingForCombination(
    _CombinationCandidate item,
  ) {
    final cached = _combinationRankingCache[item.match.fixtureId];
    if (cached != null) return cached;
    if (!SmartBetMultiMarketRankingService.hasSimulationInputs(item.analysis)) {
      return null;
    }
    final families = _selectedMarkets
        .map(_rankingFamilyForMarket)
        .whereType<String>()
        .toSet()
        .toList(growable: false);
    if (families.isEmpty) return null;
    try {
      final ranking = _multiMarketRanker.rank(
        selectedMatches: [
          SmartBetMultiMarketFixture(
            fixtureId: item.match.fixtureId,
            analysis: item.analysis,
          ),
        ],
        families: families,
      ).single;
      _combinationRankingCache[item.match.fixtureId] = ranking;
      return ranking;
    } catch (error) {
      debugPrint('B65 ranking integrato ${item.match.fixtureId}: $error');
      return null;
    }
  }

  Widget _combinationRankingPanel(_CombinationCandidate item) {
    final ranking = _rankingForCombination(item);
    final quality = item.analysis.dataConfidence;
    final qualityLabel = quality > 0 && quality <= 100
        ? '${quality.toStringAsFixed(0)}%'
        : 'non disponibile';
    final historical = _historicalEvidence?.find(
      engine: SmartBetAnalysisEngine.smartBet,
      country: item.match.country,
      league: item.match.league,
      market: item.market,
    );
    final hasSignificantHistory = historical != null &&
        historical.evidenceLevel !=
            SmartBetLeagueMarketEvidenceLevel.insufficient;
    final leaders = ranking?.familyLeaders.entries
        .map((entry) =>
            '${entry.key}: ${entry.value.market} '
            '${(entry.value.probability * 100).toStringAsFixed(1)}%')
        .toList(growable: false) ?? <String>[];

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey('b65-unified-ranking-${item.match.fixtureId}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        title: const Text(
          'RANKING STATISTICO · QUALITÀ E STORICO',
          style: TextStyle(
            color: Color(0xFF69F0AE),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: const Text(
          'Analisi integrata, senza una seconda ricerca',
          style: TextStyle(color: Colors.white54, fontSize: 10),
        ),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Qualità dati: $qualityLabel. '
              '${ranking == null ? "Simulazione per i mercati scelti non disponibile." : "Simulazione xG disponibile."}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              hasSignificantHistory
                  ? 'Storico ${item.market} in ${item.match.league}: '
                    '${historical.observedAccuracyPercent.toStringAsFixed(1)}% '
                    'su ${historical.sampleSize} pronostici risolti '
                    '(limite inferiore 95%: '
                    '${historical.wilsonLower95Percent.toStringAsFixed(1)}%).'
                  : 'Storico del mercato/campionato insufficiente'
                    '${historical == null ? "" : " (${historical.sampleSize} partite)"}.' ,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          if (leaders.isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Simulazioni per famiglia: ${leaders.join(" • ")}',
                style: const TextStyle(color: Colors.white60, fontSize: 10),
              ),
            ),
          ],
          const SizedBox(height: 6),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Le simulazioni non sono selezioni giocabili: non cambiano '
              'il mercato scelto o la quota. Lo storico non è la '
              'probabilità di questa partita. La presenza nel palinsesto '
              'italiano va verificata separatamente.',
              style: TextStyle(color: Colors.white54, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultCard(_CombinationCandidate item, int rank) {
    final result = item.analysis;
    final match = item.match;
    final scoreColor = _scoreColor(result.smartScore);
    final isComboChance = _selectedMarket == 'COMBO CHANCE';
    final isFamilyMarket = _multiMarketMode || _isFamilyMarket(_selectedMarket);
    // Family options are ranked by sporting probability, not by price.
    final modelOptions = item.familyOptions
        .where((option) => option.probability > 0)
        .toList()
      ..sort((a, b) => b.probability.compareTo(a.probability));
    final mainSport = modelOptions.isEmpty ? null : modelOptions.first;
    final sportingOptions = <String, double>{
      for (final option in modelOptions)
        option.market: option.probability.toDouble(),
      if (!modelOptions.any((option) => option.market == item.market))
        item.market: item.probability.toDouble(),
    };
    final quotedOptions = <String, double>{
      for (final option in modelOptions)
        if (option.odd != null && option.odd!.isFinite)
          option.market: option.odd!,
      if (item.odd != null && item.odd!.isFinite)
        item.market: item.odd!,
    };
    final marketOpportunity =
        const GoalVdLineMarketOpportunityService().compare(
      sportingPercent: sportingOptions,
      quotedOdds: quotedOptions,
      country: item.match.country,
      league: item.match.league,
      history: _historicalEvidence,
      selectedMarket: item.market,
    );
    final isQuotedAlternative =
        mainSport != null && mainSport.market != item.market;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF00C853).withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF00C853),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$rank',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${match.homeTeam} - ${match.awayTeam}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${GoalVdLineCompetitionOrder.displayCountry(match.country, match.league)} • '
                      '${match.league} • '
                      '${_formatDate(match.date)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),
          if (isQuotedAlternative) ...[
            Text(
              'PRONOSTICO PRINCIPALE AI: '
              '${_familyDisplayName(mainSport.market)} '
              '· ${mainSport.probability}% (quote escluse dal ranking)',
              style: const TextStyle(
                color: Color(0xFF69F0AE),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 9),
          ],
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Column(
                    children: [
                      if (isQuotedAlternative)
                        const Text(
                          'ALTERNATIVA QUOTATA',
                          style: TextStyle(color: Colors.amberAccent, fontSize: 10),
                        ),
                      Text(
                        _familyDisplayName(item.market),
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.probability}%',
                        style: const TextStyle(
                          color: Color(0xFF00C853),
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (item.originalProbability != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          'Calibrata da ${item.originalProbability}%',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'SMART SCORE',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${result.smartScore}',
                        style: TextStyle(
                          color: scoreColor,
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          GoalVdLineThreeBrainsExpansion(
            key: ValueKey('combinations-three-brains-${item.match.fixtureId}'),
            auditDetails: item.dualAnalysis == null ? null : DualEngineSummary(
              analysis: item.dualAnalysis!,
              localSelectionAuditStatus: item.auditorStatus,
            ),
            match: item.match,
            fixtureId: item.match.fixtureId,
            smartBet: item.analysis,
            dual: item.dualAnalysis,
            selectedMarket: item.market,
            selectedOdd: item.odd, selectedBookmaker: item.bookmaker,
            selectedProbability: item.probability,
          ),

          TeamStatsExpansion(match: item.match),

          if (SmartBetHighHandicapAlternativeService.needsAlternative(
            item.market,
          )) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('b62-high-handicap-alternative-combinations'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.orangeAccent.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'HANDICAP ELEVATO · SECONDA SCELTA',
                    style: TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  if (item.highHandicapAlternative != null)
                    Text(
                      '${item.highHandicapAlternative!.market} · '
                      '${item.highHandicapAlternative!.probability}% · '
                      'quota ${item.highHandicapAlternative!.odd.toStringAsFixed(2)} · '
                      '${item.highHandicapAlternative!.bookmaker}'
                      '${item.highHandicapAlternative!.withReservation ? ' · CON RISERVA' : ''}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    )
                  else
                    const Text(
                      'Nessun altro mercato con quota reale >1,20, '
                      'probabilità sufficiente e Auditor superato.',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  const SizedBox(height: 5),
                  const Text(
                    'La seconda scelta è informativa: non cambia il sistema '
                    'o la schedina già composta.',
                    style: TextStyle(color: Colors.white54, fontSize: 10),
                  ),
                ],
              ),
            ),
          ],

          if (isComboChance) _comboChanceSection(result, match.fixtureId),

          if (isFamilyMarket) ...[
            const SizedBox(height: 12),
            _familyBreakdownSection(item),
          ],

          if (!isComboChance) ...[
            const SizedBox(height: 10),
            _combinationRankingPanel(item),
          ],

          const SizedBox(height: 10),

          if (item.odd != null) ...[
            Text(
              'Quota: ${item.odd!.toStringAsFixed(2)}'
              '${item.bookmaker?.trim().isNotEmpty == true ? ' • ${item.bookmaker}' : ''}',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
          ] else if (isComboChance) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.orangeAccent.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: Colors.orangeAccent.withValues(alpha: 0.22),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.hub_outlined,
                    size: 16,
                    color: Colors.orangeAccent,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'MODELLO GOALVDLINE • probabilità congiunta stimata. '
                      'Nessuna quota bookmaker associata.',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 10,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],

          Text(
            'Rischio pre-analisi: ${result.risk}',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 10),
          GoalVdLineMarketOpportunityPanel(report: marketOpportunity),
          GoalVdLineExtraMarketsPanel(analysis: result, match: item.match),
          GoalVdLineQuoteLabLink(match:item.match,italianBookmakerOnly:_italyScheduleOnly),
          const Divider(color: Colors.white12),
          Align(
            alignment: Alignment.centerRight,
            child: AddToPersonalCouponButton(
              fixtureId: item.match.fixtureId.toString(),
              match: '${item.match.homeTeam} - ${item.match.awayTeam}',
              country: item.match.country,
              league: item.match.league,
              kickoffAt: DateTime.tryParse(item.match.date),
              bookmaker: item.bookmaker,
              market: item.market,
              source: 'Combinazioni AI',
              aiPrimaryMarket: mainSport?.market,
              aiPrimaryProbability: mainSport?.probability.toDouble(),
              probability: item.probability.toDouble(),
              odds: item.odd,
            ),
          ),
        ],
      ),
    );
  }

  // P23B2F — Condivide esattamente la combinazione attualmente visibile.
  // Le quote mancanti non vengono stimate o sostituite.
  Future<void> _shareCurrentCombination(BuildContext buttonContext) async {
    if (_results.isEmpty || _loading) return;

    final isSystem =
        _outputMode == _CombinationOutputMode.system &&
        _systemResults.isNotEmpty &&
        _selectedSystemIndex < _systemResults.length;
    final title = isSystem
        ? _systemResults[_selectedSystemIndex].name
        : 'TOP ${_results.length} • $_selectedMarketLabel';
    final allOddsAvailable = _results.every(
      (item) => item.odd != null && item.odd!.isFinite && item.odd! >= 1.0,
    );
    double totalOdd = 1.0;
    if (allOddsAvailable) {
      for (final item in _results) {
        totalOdd *= item.odd!;
      }
    }
    final averageProbability =
        _results.fold<int>(0, (sum, item) => sum + item.probability) /
        _results.length;

    final message = StringBuffer()
      ..writeln('GOALVDLINE — COMBINAZIONI AI')
      ..writeln(title)
      ..writeln()
      ..writeln('${_results.length} eventi')
      ..writeln(
        allOddsAvailable && totalOdd.isFinite
            ? 'Quota totale: ${totalOdd.toStringAsFixed(2)}'
            : 'Quota totale: non disponibile (quote reali incomplete)',
      )
      ..writeln(
        'Probabilità media stimata: '
        '${averageProbability.toStringAsFixed(1)}%',
      )
      ..writeln();

    for (var index = 0; index < _results.length; index++) {
      final item = _results[index];
      final league = item.match.league.trim();
      message
        ..writeln(
          '${index + 1}. '
          '${item.match.homeTeam} - ${item.match.awayTeam}',
        )
        ..writeln(
          '   ${item.market} • ${item.probability}%'
          '${item.odd == null || !item.odd!.isFinite || item.odd! < 1 ? ' • quota non disponibile' : ' • quota ${item.odd!.toStringAsFixed(2)}'}',
        );
      if (league.isNotEmpty) {
        message.writeln('   $league');
      }
      if (item.bookmaker?.trim().isNotEmpty == true) {
        message.writeln('   ${item.bookmaker!.trim()}');
      }
    }
    message
      ..writeln()
      ..writeln(
        'Stime statistiche, non garanzie di risultato. '
        'Gioca responsabilmente.',
      );

    final box = buttonContext.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
        text: message.toString(),
        subject: 'GoalVdLine — $title',
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: const Text(
          'Combinazioni GoalVdLine',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        children: [
          const Row(
            children: [
              Icon(Icons.auto_awesome, color: Color(0xFF00C853), size: 29),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Trova le combinazioni migliori',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            _multiMarketRankingEnabled
                ? 'Indica quante partite vuoi: GoalVdLine cerca automaticamente le migliori per i mercati consentiti.'
                : _xPremiumEnabled
                ? 'Indica quante partite vuoi e premi AVVIA: GoalVdLine individua automaticamente le X piu favorevoli.'
                : 'Scegli un mercato e GoalVdLine scansionera le partite del periodo '
                      'selezionato, mostrando quelle con la probabilita piu alta '
                      'nella pre-analisi.',
            style: const TextStyle(color: Colors.white54, height: 1.4),
          ),

          const SizedBox(height: 8),

          Text(
            _multiMarketRankingEnabled
                ? 'Ranking multimercato: probabilita sportive senza quote.'
                : _xPremiumEnabled
                ? 'X Premium: quote non consultate; probabilita simulative senza valore economico stimato.'
                : _isSpecialSelected
                ? 'Altri: sola osservazione, senza quote né pronostici calibrati. '
                  'I filtri SmartScore e probabilità non certificano queste simulazioni.'
                : _selectedMarket == 'COMBO CHANCE'
                ? 'Modalità modello: migliori Combo Chance per probabilità congiunta stimata. Nessuna quota bookmaker richiesta.'
                : 'Filtro automatico: solo selezioni con quota reale > 1.20.',
            style: TextStyle(
              color: Colors.orangeAccent,
              fontSize: 11,
              height: 1.35,
            ),
          ),

          const SizedBox(height: 16),

          _periodSelector(),

          const SizedBox(height: 18),

          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: Material(
              color: Colors.transparent,
              child: SwitchListTile(
                value: _italyScheduleOnly,
              activeThumbColor: const Color(0xFF00C853),
              title: const Text(
                'Palinsesto Italia',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text(
                _italyScheduleOnly
                    ? 'Campionati compatibili e quote di marchi presenti in Italia. '
                      'Il feed non certifica il singolo palinsesto .it; '
                      'controlla la disponibilità prima di giocare.'
                    : 'Tutte le partite e i campionati disponibili da API-Football.',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
              onChanged: (_loading || _checkingOdds)
                  ? null
                  : (value) {
                      setState(() {
                        _italyScheduleOnly = value;
                        // The available-fixture count belongs to the previous
                        // Italian/global filter; don't display a stale count.
                        _periodAvailableFixtureCount = null;
                        _selectedAvailableFixtureCount = null;
                        _results.clear();
                        _xPremiumSelectedMatches.clear();
                        _xPremiumResults.clear();
                        _errorMessage = null;
                        _processed = 0;
                        _total = 0;
                      });
                    },
              ),
            ),
          ),

          const SizedBox(height: 18),

          _competitionSelector(),

          const SizedBox(height: 22),

          const Text(
            'COSA VUOI TROVARE?',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),

          const SizedBox(height: 10),

          // B65: rimosso il secondo interruttore del Ranking multimercato.
          // Il motore resta in uso nel pannello dei risultati Combinazioni.
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Il Ranking multimercato è integrato nei risultati: '
              'qualità dei dati, simulazioni e storico sono consultabili '
              'senza ripetere la ricerca.',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'X PREMIUM — INTELLIGENZA PAREGGI',
              style: TextStyle(
                color: Colors.orangeAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: const Text(
              'Modalita dedicata, senza alterare le combinazioni classiche.',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
            value: _xPremiumEnabled,
            activeThumbColor: Colors.orangeAccent,
            onChanged: (_loading || _xPremiumChoosing)
                ? null
                : (value) {
                    setState(() {
                      _xPremiumEnabled = value;
                      if (value) {
                        _multiMarketRankingEnabled = false;
                        _allExtraMarketFamily = null;
        _allExtraGroupId = null;
                        _selectedMarkets.removeWhere(
                            GoalVdLineExtraMarketsService.isExtraMarket);
                        _selectedMarket = _selectedMarkets.isEmpty
                            ? '' : _selectedMarkets.last;
                        _specialMarketObservations.clear();
                      }
                      _multiMarketResults.clear();
                      _xPremiumResults.clear();
                      _results.clear();
                      _systemResults.clear();
                      _errorMessage = null;
                      _processed = 0;
                      _total = 0;
                      _errors = 0;
                    });
                  },
          ),
          if (_xPremiumEnabled)
            _xPremiumControls()
          else if (_multiMarketRankingEnabled)
            _multiMarketControls()
          else
            _marketSelector(),

          if (!_xPremiumEnabled &&
              !_multiMarketRankingEnabled &&
              _selectedMarket == 'COMBO CHANCE') ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orangeAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.orangeAccent.withValues(alpha: 0.28),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 17,
                    color: Colors.orangeAccent,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Combo Chance è una stima del modello GoalVdLine: '
                      'combina più condizioni sulla distribuzione dei possibili '
                      'punteggi. Non è una quota bookmaker.',
                      style: TextStyle(
                        color: Colors.white60,
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (!_xPremiumEnabled && !_multiMarketRankingEnabled) ...[
            const SizedBox(height: 20),

            if (_isSpecialSelected) ...[
              const Text(
                'Ricerca esplorativa: fino a 45 partite per pagina, '
                'distribuite fra campionati. Confronto limitato alla pagina. '
                'I filtri delle previsioni ufficiali non si applicano.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
              ),
              const SizedBox(height: 12),
              const Text('STIMA SPERIMENTALE MINIMA',
                style: TextStyle(color: Colors.white70, fontSize: 12,
                    fontWeight: FontWeight.bold)),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final minimum in [0, 40, 50, 60, 70, 80])
                  ChoiceChip(
                    key: ValueKey('b83-observation-min-$minimum'),
                    label: Text(minimum == 0 ? 'Tutte' : '≥ $minimum%'),
                    selected: _minimumObservationProbability == minimum,
                    onSelected: _loading ? null : (_) => setState(() {
                      _minimumObservationProbability = minimum;
                      if (_observationScope == _currentObservationScope) {
                        _applyObservationFilter();
                      }
                    }),
                  ),
              ]),
              const Text('Filtro sulla stima sperimentale di riferimento. '
                'Stime N/D non mostrate; i modelli in shadow restano confrontabili. '
                'Non indica affidabilità verificata.',
                style: TextStyle(color: Colors.white54, fontSize: 11)),
            ] else ...[
            const Text(
              'SMARTSCORE MINIMO',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),

            const SizedBox(height: 8),

            _smartScoreSelector(),
            const SizedBox(height: 6),
            const Text(
              'Lo SmartScore misura la qualità complessiva: non è la '
              'probabilità del mercato selezionato.',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
            const SizedBox(height: 14),
            const Text(
              'PROBABILITÀ MINIMA DEL MERCATO',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 8),
            _marketProbabilitySelector(),

            ],
            const SizedBox(height: 20),

            const Text(
              'MODALITÀ RISULTATO',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 9),
            if (!_isSpecialSelected)
              _outputModeSelector()
            else
              const Text(
                'Solo osservazione: salvataggio personale manuale; '
                'nessuna schedina o sistema automatico.',
                key: Key('b79-no-special-coupon'),
                style: TextStyle(
                  color: Colors.orangeAccent, fontSize: 11,
                ),
              ),

            if (!_isSpecialSelected &&
                _outputMode == _CombinationOutputMode.system) ...[
              const SizedBox(height: 12),
              _systemControls(),
            ],

            const SizedBox(height: 20),

            Row(
              children: [
                Expanded(
                  child: Text(
                    _outputMode == _CombinationOutputMode.system
                        ? 'EVENTI PER COMBINAZIONE'
                        : 'NUMERO RISULTATI',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F2937),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF00C853).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '$_topCount partite',
                    style: const TextStyle(
                      color: Color(0xFF00C853),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),

            Slider(
              value: _topCount.toDouble(),
              min: 3,
              max: 15,
              divisions: 12,
              label: '$_topCount',
              onChanged: _loading
                  ? null
                  : (value) {
                      setState(() {
                        _topCount = value.round();
                        _results.clear();
                      });
                    },
            ),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                Text(
                  '3',
                  style: TextStyle(color: Colors.white38, fontSize: 11),
                ),
                Text(
                  '15',
                  style: TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  (_loading ||
                      _checkingOdds ||
                      (_multiMarketRankingEnabled &&
                          _multiMarketFamilies.isEmpty) ||
                      (!_xPremiumEnabled &&
                          !_multiMarketRankingEnabled &&
                          _selectedMarkets.isEmpty &&
                          !_isSpecialSelected))
                  ? null
                  : (_xPremiumEnabled
                        ? _findXPremium
                        : _multiMarketRankingEnabled
                        ? _findMultiMarketRanking
                        : _findCombinations),
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.manage_search),
              label: Text(
                _loading
                    ? 'RICERCA IN CORSO...'
                    : _xPremiumEnabled
                    ? 'AVVIA X PREMIUM • $_topCount PARTITE'
                    : _multiMarketRankingEnabled
                    ? 'AVVIA MULTIMERCATO • $_topCount PARTITE'
                    : _isSpecialSelected
                    ? 'ANALIZZA MERCATI SELEZIONATI'
                    : _outputMode == _CombinationOutputMode.system
                    ? 'CREA SISTEMA $_selectedMarketLabel'
                    : 'TROVA LE MIGLIORI '
                          '$_selectedMarketLabel',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF00C853),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),

          if (_loading) ...[
            const SizedBox(height: 15),
            LinearProgressIndicator(
              value: _total > 0 ? (_processed / _total).clamp(0.0, 1.0) : null,
              minHeight: 7,
              borderRadius: BorderRadius.circular(20),
            ),
            const SizedBox(height: 7),
            Text(
              _checkingOdds
                  ? 'Controllo quote reali > 1.20...'
                  : _total > 0
                  ? 'Analizzate $_processed / '
                        '$_total partite'
                  : 'Caricamento partite...',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ],

          if (_errorMessage != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                children: [
                  const Icon(Icons.cloud_off, color: Colors.orangeAccent),
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, height: 1.4),
                  ),
                ],
              ),
            ),
          ],

          if (_xPremiumEnabled && _xPremiumResults.isNotEmpty)
            _xPremiumResultList(),

          if (_multiMarketRankingEnabled && _multiMarketResults.isNotEmpty)
            _multiMarketResultList(),

          // Non mostrare selezioni provvisorie prima della verifica quote
          // e dell'Auditor, soprattutto con Palinsesto Italia attivo.
          if (!_loading && !_checkingOdds && !_xPremiumEnabled &&
              !_multiMarketRankingEnabled && !_isSpecialSelected &&
              _results.isNotEmpty) ...[
            const SizedBox(height: 24),

            if (_outputMode == _CombinationOutputMode.system &&
                _systemResults.isNotEmpty) ...[
              _systemResultSelector(),
              const SizedBox(height: 18),
            ],

            Row(
              children: [
                Text(
                  _outputMode == _CombinationOutputMode.system &&
                          _systemResults.isNotEmpty
                      ? '${_systemResults[_selectedSystemIndex].name} • '
                            '$_selectedMarketLabel'
                      : 'TOP ${_results.length} '
                            '$_selectedMarketLabel',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (!_loading)
                  Text(
                    _outputMode == _CombinationOutputMode.system
                        ? 'SISTEMA'
                        : _results.isNotEmpty &&
                            _results.every((item) =>
                                item.auditorStatus == 'CONFERMATA' ||
                                item.auditorStatus == 'CON RISERVA')
                        ? 'QUOTE + AUDITOR LOCALE'
                        : 'PRE-ANALISI',
                    style: const TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),

            if (_italyScheduleOnly) ...[
              const SizedBox(height: 6),
              const Text(
                'QUOTE DA FEED INTERNAZIONALE • Marchio presente in Italia, '
                'ma partita e mercato sul sito .it non certificati. '
                'Verifica sul bookmaker prima di giocare.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 10),
              ),
            ],

            if (!_loading &&
                _outputMode == _CombinationOutputMode.single &&
                _results.length < _topCount) ...[
              const SizedBox(height: 8),
              Text(
                '${_results.length} selezioni con quota nel feed su $_topCount richieste. '
                'Le stime aggiuntive, se presenti, sono mostrate separatamente.',
                key: const Key('b51-combinations-partial-count'),
                style: const TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_results.length >= 2) ...[
              GoalVdLineCouponRiskNotice(
                report: const GoalVdLineCouponRiskService().evaluate(
                  _results.map((pick) => GoalVdLineCouponRiskSelection(
                    fixtureId: pick.match.fixtureId.toString(),
                    probabilityPercent: pick.probability.toDouble(),
                    realOdd: pick.odd,
                  )),
                ),
              ),
              const SizedBox(height: 12),
            ],
            ..._groupedResultWidgets(),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: Builder(
                builder: (buttonContext) => OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _shareCurrentCombination(buttonContext),
                  icon: const Icon(Icons.ios_share_outlined),
                  label: const Text('CONDIVIDI SCHEDINA'),
                ),
              ),
            ),
          ],

          if (!_xPremiumEnabled &&
              !_multiMarketRankingEnabled &&
              !_isSpecialSelected &&
              !_loading &&
              _combinationFixtureCount > 0 &&
              _outputMode == _CombinationOutputMode.single &&
              _results.length < _topCount) ...[
            const SizedBox(height: 12),
            Text(
              'DIAGNOSTICA RICERCA • '
              'Partite: $_combinationFixtureCount • '
              'Previsioni sportive: $_combinationSportsCount • '
              'Analisi avanzate valide: $_combinationDeepCount • '
              'Selezioni con quota nel feed e soglia idonee: $_combinationQuotedCount • '
              'Bloccate dall’Auditor: $_combinationAuditRejected',
              key: const Key('b52-combinations-search-diagnostics'),
              style: const TextStyle(
                color: Colors.white54, fontSize: 11, height: 1.4,
              ),
            ),
          ],

          if (!_xPremiumEnabled &&
              !_multiMarketRankingEnabled &&
              !_isSpecialSelected &&
              !_loading &&
              (_results.isEmpty ||
                  (_outputMode == _CombinationOutputMode.single &&
                      _results.length < _topCount)) &&
              !SettingsStore.instance.onlyPlayablePredictions &&
              _sportsOnlyPreview.any((item) => !_results.any(
                    (pick) => pick.match.fixtureId == item.match.fixtureId,
                  ))) ...[
            const SizedBox(height: 18),
            const Text(
              'ALTRE STIME AI — NON CONFERMATE PER LA SCHEDINA',
              style: TextStyle(color: Colors.orangeAccent,
                  fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 7),
            const Text(
              'Stime sportive disponibili ma non confermate per questa schedina. '
              'La quota potrebbe essere assente, pari o inferiore a 1,20, '
              'non verificata o la selezione potrebbe non avere superato '
              'i controlli. Non sono eventi giocabili confermati.',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 10),
            ..._sportsOnlyPreview
                .where((item) => !_results.any(
                      (pick) => pick.match.fixtureId == item.match.fixtureId,
                    ))
                .take(math.max(0, _topCount - _results.length))
                .map((item) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${item.match.homeTeam} - ${item.match.awayTeam}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    GoalVdLineCompetitionOrder.matchCompetitionLabel(
                      item.match.country, item.match.league,
                    ),
                    key: const Key('b49-combinations-preview-competition'),
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${item.market} · stima ${item.probability}% · selezione non confermata'
                      '${!_acceptsMarketProbability(item.probability) ? ' · sotto soglia' : ''}',
                    style: const TextStyle(color: Colors.orangeAccent,
                        fontSize: 11)),
                  if (item.dualAnalysis != null) ...[
                    const SizedBox(height: 10),
                    DualEngineSummary(analysis: item.dualAnalysis!),
                  ],
                ],
              ),
            )),
          ],

          if (!_xPremiumEnabled &&
              !_multiMarketRankingEnabled &&
              !_isSpecialSelected &&
              !_loading &&
              _results.isEmpty &&
              _processed > 0 &&
              _errorMessage == null) ...[
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'Nessun risultato disponibile '
                'per $_selectedMarketLabel con i '
                'filtri scelti e quota reale superiore a 1,20.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, height: 1.4),
              ),
            ),
          ],

          if (!_xPremiumEnabled && !_loading && _errors > 0) ...[
            const SizedBox(height: 10),
            Text(
              '$_errors partite non sono state '
              'analizzate per dati insufficienti '
              'o errore temporaneo.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.orangeAccent, fontSize: 10),
            ),
          ],

          if (_isSpecialSelected && !_loading &&
              _observationScope == _currentObservationScope &&
              _observationEligible > 0) ...[
            const SizedBox(height: 12),
            Text(
              'Partite eleggibili all’avvio: $_observationEligible · '
              'Controllate: $_processed/$_total · '
              'Elaborate: $_observationAnalyzed · '
              'Con stime: $_observationNumeric · '
              'Risultati mostrati: ${_specialMarketObservations.length}',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            if (_observationNumeric == 0) ...[
              Text(_observationMissingEvidence ?? (_observationNeedsTimeline
                  ? 'Nessuna stima: servono cronologie verificate del campionato (100 partite e 14 giornate).'
                  : 'Nessuna stima disponibile per questo mercato nel campione analizzato.'),
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
              if (_observationNeedsTimeline)
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => GoalVdLineEventStudyScreen(availableLeagues: {
                      for (final m in _observationSnapshot)
                        if (m.leagueId > 0) m.leagueId: '${m.country} · ${m.league}',
                    }))),
                  icon: const Icon(Icons.timeline), label: const Text('Studio cronologia gol')),
            ] else if (_minimumObservationProbability > 0 &&
                _specialMarketObservations.isEmpty)
              Text('Nessuna stima della pagina raggiunge '
                  '$_minimumObservationProbability%.',
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 11)),
            if (_observationCooldown)
              const Text(
                'Scansione interrotta per limite del provider. '
                'Ripetere dopo la pausa.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
              ),
            if (_observationOffset > 0 ||
                _observationOffset + _total < _observationEligible)
              const Text(
                'Copertura parziale: ogni pagina mostra i propri risultati, '
                'non una classifica dell’intero calendario.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
              ),
            if (!_observationCooldown &&
                _observationOffset + _total < _observationEligible)
              OutlinedButton(
                onPressed: () => _findObservationalMarkets(
                  offset: _observationOffset + _total,
                ),
                child: const Text('Analizza la pagina successiva'),
              ),
          ],
          _specialObservationResults(),
          const SizedBox(height: 14),

          const Text(
            'Le percentuali mostrate sono stime '
            'del modello GoalVdLine e non '
            'garantiscono l’esito della partita.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white30, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }
}
