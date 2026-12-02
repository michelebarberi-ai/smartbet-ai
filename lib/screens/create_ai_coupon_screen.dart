import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../widgets/add_to_personal_coupon_button.dart';
import '../widgets/goalvdline_market_opportunity_panel.dart';
import '../widgets/goalvdline_extra_markets_panel.dart';
import '../services/goalvdline_market_opportunity_service.dart';
import '../services/smartbet_analysis_history_store.dart';
import '../services/smartbet_league_market_reliability_service.dart';
import 'package:share_plus/share_plus.dart';

import '../ai/smartcore.dart';
import '../models/analysis_result.dart';
import '../models/match_model.dart';
import '../repositories/match_repository.dart';
import '../services/odds_service.dart';
import '../services/goalvdline_odds_scan_guard.dart';
import '../services/goalvdline_quote_policy.dart';
import '../services/goalvdline_coupon_risk_service.dart';
import '../services/goalvdline_coupon_market_policy.dart';
import '../widgets/goalvdline_coupon_risk_notice.dart';
import '../services/football_competition_catalog_service.dart';
import '../services/italian_bookmaker_market_filter.dart';
import '../services/italy_schedule_filter.dart';
import '../services/goalvdline_coupon_probability_policy.dart';
import '../services/goalvdline_coupon_screening_policy.dart';
import '../services/goalvdline_coupon_ready_notifier.dart';
import '../services/goalvdline_ready_coupon_local_store.dart';
import '../services/goalvdline_three_coupon_system.dart';
import '../services/smartbet_market_probability_service.dart';
import '../services/smartbet_high_handicap_alternative_service.dart';
import '../services/smartbet_reliability_service.dart';
import '../services/smartbet_ai_service.dart';
import '../services/smartbet_analysis_cache.dart';
import '../services/smartbet_local_auditor.dart';
import '../services/dual_engine_analysis_service.dart';
import '../services/smartbet_analysis_registration_service.dart';
import '../widgets/dual_engine_summary.dart';
import '../widgets/goalvdline_three_brains_expansion.dart';
import '../widgets/goalvdline_three_coupon_viewer.dart';
import '../services/goalvdline_market_relation_service.dart';
import '../services/smartbet_live_calibration_service.dart';
import '../services/smartbet_device_learning_preferences.dart';
import '../widgets/team_stats_expansion.dart';
import '../widgets/competition_filter_sheet.dart';
import '../services/goalvdline_competition_order.dart';

class CreateAiCouponScreen extends StatefulWidget {
  const CreateAiCouponScreen({super.key});

  @override
  State<CreateAiCouponScreen> createState() => _CreateAiCouponScreenState();
}

enum _CouponRisk { prudent, balanced, aggressive }

enum _CouponMode { automatic, manual }

enum _CouponPeriod { today, weekend, next3Days, custom }

class _PreCandidate {
  final MatchModel match;
  final AnalysisResult analysis;
  final int bestProbability;

  const _PreCandidate({
    required this.match,
    required this.analysis,
    required this.bestProbability,
  });
}

class _CouponPick {
  final MatchModel match;
  final AnalysisResult analysis;
  final String market;
  final int probability;

  /// Valore grezzo del modello, mai sostituito nello storico.
  final int? rawProbability;
  final double? odd;
  final String bookmaker;
  final double edge;
  final double expectedValue;
  final double rankScore;
  final bool adaptive;
  final String auditorStatus;
  final DualEngineAnalysis? dualAnalysis;
  final SmartBetHighHandicapAlternative? highHandicapAlternative;

  const _CouponPick({
    required this.match,
    required this.analysis,
    required this.market,
    required this.probability,
    this.rawProbability,
    required this.odd,
    required this.bookmaker,
    required this.edge,
    required this.expectedValue,
    required this.rankScore,
    required this.adaptive,
    this.auditorStatus = 'NON VERIFICATO',
    this.dualAnalysis,
    this.highHandicapAlternative,
  });

  int get originalProbability => rawProbability ?? probability;

  bool get hasLiveCalibration =>
      rawProbability != null && rawProbability != probability;

  int? get reliabilityScore => SmartBetReliabilityService.score(
    analysis: analysis,
    market: market,
    probability: probability,
  );

  _CouponPick withDualAnalysis(DualEngineAnalysis value) {
    return _CouponPick(
      match: match,
      analysis: analysis,
      market: market,
      probability: probability,
      rawProbability: rawProbability,
      odd: odd,
      bookmaker: bookmaker,
      edge: edge,
      expectedValue: expectedValue,
      rankScore: rankScore,
      adaptive: adaptive,
      auditorStatus: auditorStatus,
      dualAnalysis: value,
      highHandicapAlternative: highHandicapAlternative,
    );
  }
}

class _PortfolioShadow {
  final String name;
  final List<_CouponPick> picks;

  const _PortfolioShadow({required this.name, required this.picks});
}

typedef _SportsPreview = ({
  MatchModel match,
  AnalysisResult analysis,
  String market,
  int probability,
  DualEngineAnalysis? dualAnalysis,
});

class _CreateAiCouponScreenState extends State<CreateAiCouponScreen> {
  // Analisi AI read-only: mai aggiunta automaticamente a una schedina.
  final List<_SportsPreview> _sportsOnlyPreview = [];
  final OddsService _oddsService = OddsService();
  final SmartBetAiService _aiService = SmartBetAiService();
  final SmartBetAnalysisCache _analysisCache = SmartBetAnalysisCache.instance;
  final DualEngineAnalysisService _dualEngineService =
      DualEngineAnalysisService();

  // PATCH 02 — AUDITED SCHEDINA

  _CouponMode _mode = _CouponMode.automatic;
  _CouponRisk _risk = _CouponRisk.balanced;

  _CouponPeriod _period = _CouponPeriod.today;
  DateTimeRange? _customPeriod;
  int _count = 5;
  // Limite sulle stime dei singoli mercati, distinto dallo SmartScore.
  // Standard conserva il recupero adattivo esistente (minimo 55%).
  int _minimumCouponProbability = 65;

  bool _loading = false;
  bool _threeSystemLoading = false;
  final SmartBetDeviceLearningPreferences _deviceLearningPreferences =
      const SmartBetDeviceLearningPreferences();
  bool _deviceLearningReady = false;
  // Sessione sperimentale: preferenza globale locale, OFF di default.
  bool _liveLearningOptIn = false;
  SmartBetLiveCalibrationSession? _liveLearningSession;
  String? _liveLearningStatus;

  Future<void> _prepareLiveLearning() async {
    // La preferenza può essere stata cambiata nelle Impostazioni.
    // Rileggerla per ogni nuova generazione evita stati obsoleti.
    _liveLearningOptIn = await _deviceLearningPreferences.loadEnabled();
    _liveLearningSession = null;
    if (!_liveLearningOptIn) {
      _liveLearningStatus = null;
      return;
    }
    try {
      final session = await const SmartBetLiveCalibrationService().prepare(
        optedIn: true,
      );
      _liveLearningSession = session;
      _liveLearningStatus = session.eligibleMarkets == 0
          ? 'Nessun mercato ha superato le verifiche: probabilità originali.'
          : '${session.eligibleMarkets} mercati idonei al trial. '
                'La correzione è applicata solo ai mercati con gate positivo.';
    } catch (error) {
      _liveLearningStatus =
          'Apprendimento non disponibile: uso esclusivo delle probabilità originali.';
      debugPrint('GOALVDLINE LIVE LEARNING FAIL CLOSED: $error');
    }
    if (mounted) setState(() {});
  }

  int _livePercent(String market, int original, int fixtureId) =>
      _liveLearningSession
          ?.evaluate(
            market: market,
            originalPercent: original,
            fixtureId: fixtureId,
          )
          .percent ??
      original;

  /// La scelta rimane esclusivamente nel dispositivo corrente.
  /// Se il caricamento non riesce, l'apprendimento live resta OFF.
  Future<void> _restoreDeviceLearningPreference() async {
    final enabled = await _deviceLearningPreferences.loadEnabled();
    if (!mounted) return;
    setState(() {
      _liveLearningOptIn = enabled;
      _deviceLearningReady = true;
    });
  }

  // Calendario completo per impostazione predefinita. Il Palinsesto Italia
  // e' SOLO una verifica opzionale di quote per fixture, non una whitelist.
  bool _italyScheduleOnly = GoalVdLineQuotePolicy.italianOnlyByDefault;
  final _competitionCatalog = const FootballCompetitionCatalogService();
  Map<String, FootballCompetitionCatalogEntry> _catalogByKey = const {};
  final Set<String> _selectedCompetitionKeys = <String>{};

  bool _competitionPasses(MatchModel match) =>
      _selectedCompetitionKeys.isEmpty ||
      _selectedCompetitionKeys.contains('id:${match.leagueId}') ||
      _selectedCompetitionKeys.contains(CompetitionFilterSheet.keyFor(match));

  // Nessuna verifica bookmaker prima dell'analisi sportiva.
  List<MatchModel> _applyCompetitionFilter(List<MatchModel> matches) =>
      matches.where(_competitionPasses).toList();

  String _phase = '';

  int _processed = 0;
  int _total = 0;
  int _errors = 0;
  int _oddsProcessed = 0;
  int _oddsTotal = 0;
  // Diagnostica read-only dei filtri della generazione automatica.
  int _couponFixtureCount = 0;
  int _couponPreliminaryCount = 0;
  int _couponDeepCount = 0;
  int _couponQuotedCount = 0;
  int _couponAuditRejected = 0;
  final Map<int, OddsLookupDiagnostic> _couponQuoteDiagnostics = {};
  final Set<int> _couponFixturesWithEligibleQuotes = {};
  int _couponQuoteSkippedDueToOutage = 0;

  void _recordCouponOddsLookup(int fixtureId, FixtureMarketOdds? odds) {
    final diagnosis = _oddsService.diagnosticFor(
      fixtureId: fixtureId,
      italianBookmakerOnly: _italyScheduleOnly,
    );
    if (diagnosis != null) _couponQuoteDiagnostics[fixtureId] = diagnosis;
    if (_hasRealQuotedMarket(odds)) {
      _couponFixturesWithEligibleQuotes.add(fixtureId);
    }
  }

  String get _couponOddsDiagnosticText {
    final diagnoses = _couponQuoteDiagnostics.values.toList();
    int count(OddsLookupStatus status) =>
        diagnoses.where((item) => item.status == status).length;
    final errors = count(OddsLookupStatus.quotaOrRateLimit) +
        count(OddsLookupStatus.upstreamUnavailable) +
        count(OddsLookupStatus.providerError) +
        count(OddsLookupStatus.networkError) +
        count(OddsLookupStatus.invalidPayload);
    final withoutCoverage = count(OddsLookupStatus.noFeedRows) +
        count(OddsLookupStatus.noBookmakers);
    final filtered = count(OddsLookupStatus.noItalianBookmakers) +
        count(OddsLookupStatus.unsupportedMarkets);
    final insufficientPrice = count(OddsLookupStatus.available) -
        _couponFixturesWithEligibleQuotes.length;
    final quota = count(OddsLookupStatus.quotaOrRateLimit);
    final skippedForCooldown = count(OddsLookupStatus.providerCooldownActive);
    final proxyConfig = count(OddsLookupStatus.proxyConfigurationError);
    final proxyAccess = count(OddsLookupStatus.proxyAccessDenied);
    final routeMissing = count(OddsLookupStatus.proxyRouteUnavailable);
    final network = count(OddsLookupStatus.networkError);
    final malformed = count(OddsLookupStatus.invalidPayload);
    final upstream = count(OddsLookupStatus.upstreamUnavailable);
    final provider = count(OddsLookupStatus.providerError);
    final statusCounts = <int, int>{};
    for (final item in diagnoses) {
      if (item.httpStatus == null) continue;
      statusCounts.update(item.httpStatus!, (v) => v + 1, ifAbsent: () => 1);
    }
    final httpSummary = statusCounts.isEmpty ? 'N/D'
        : (statusCounts.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
            .map((e) => '${e.key}×${e.value}').join(', ');
    return 'QUOTE REALI — richieste HTTP: ${diagnoses.length - skippedForCooldown} • '
        'evitate durante pausa API: $skippedForCooldown • '
        'con mercati quotati >1,20: ${_couponFixturesWithEligibleQuotes.length} • '
        'senza offerte dal feed: $withoutCoverage • '
        'bookmaker/mercati non utilizzabili: $filtered • '
        'quote presenti ma non idonee: ${math.max(0, insufficientPrice)} • '
        'errori: ${errors + proxyConfig + proxyAccess + routeMissing} '
        '(HTTP: $httpSummary; quota: $quota, proxy non configurato: $proxyConfig, '
        'accesso negato: $proxyAccess, rotta assente: $routeMissing, '
        'server/upstream: $upstream, provider: $provider, '
        'rete: $network, risposta non valida: $malformed) • '
        'non interrogate per guasto ripetuto: $_couponQuoteSkippedDueToOutage.';
  }

  String get _couponNoOddsExplanation {
    final diagnoses = _couponQuoteDiagnostics.values;
    if (diagnoses.any((d) =>
        d.status == OddsLookupStatus.proxyConfigurationError)) {
      return 'Il proxy quote risponde che manca la configurazione '
          'della chiave API sul server. Non è un problema delle partite '
          'né dei filtri: serve verificare il servizio backend.';
    }
    if (diagnoses.any((d) =>
        d.status == OddsLookupStatus.proxyAccessDenied ||
        d.status == OddsLookupStatus.proxyRouteUnavailable)) {
      return 'Il proxy delle quote ha negato l’accesso o non espone '
          'la rotta richiesta. Controllare configurazione e deployment '
          'del backend, non modificare i pronostici.';
    }
    if (diagnoses.any((d) =>
        d.status == OddsLookupStatus.quotaOrRateLimit ||
        d.status == OddsLookupStatus.providerCooldownActive)) {
      return 'Il fornitore sportivo ha raggiunto il limite delle richieste '
          'e il server ha sospeso temporaneamente le interrogazioni. '
          'Non significa che le partite siano prive di quote: '
          'una nuova ricerca va effettuata solo dopo il ripristino '
          'del servizio, senza forzare richieste durante la pausa.';
    }
    if (diagnoses.any((d) =>
        d.status == OddsLookupStatus.upstreamUnavailable ||
        d.status == OddsLookupStatus.providerError ||
        d.status == OddsLookupStatus.networkError ||
        d.status == OddsLookupStatus.invalidPayload)) {
      return 'Il recupero quote ha restituito errori del server, '
          'del provider o di rete. '
          '${_couponQuoteSkippedDueToOutage > 0
              ? 'La scansione è stata fermata dopo errori consecutivi '
                  'per evitare richieste inutili. '
              : ''}'
          'Non sappiamo se le partite non interrogate siano giocabili.';
    }
    if (_couponFixturesWithEligibleQuotes.isEmpty) {
      return 'Non sono state trovate quote reali superiori a 1,20 '
          'nei mercati supportati per le partite esaminate.';
    }
    return 'Le quote trovate non hanno superato anche i requisiti '
        'sportivi e i controlli richiesti.';
  }

  String? _error;
  String? _notice;

  final List<_CouponPick> _results = [];
  SmartBetLeagueMarketReliabilityReport? _marketHistoryReadOnly;

  Future<void> _loadMarketHistoryReadOnly() async {
    try {
      final history = SmartBetAnalysisHistoryStore.instance;
      await history.initialize();
      final report = const SmartBetLeagueMarketReliabilityService().evaluate(
        records: history.records,
        asOf: DateTime.now().toUtc(),
      );
      if (mounted) setState(() => _marketHistoryReadOnly = report);
    } catch (error) {
      debugPrint('B78: market history unavailable: $error');
    }
  }

  // P3B — portfolio automatico attivo.
  //
  // _results continua a rappresentare la schedina attualmente
  // visualizzata, così summary/card/share possono essere riutilizzati.
  final List<_PortfolioShadow> _portfolioResults = [];
  int _selectedPortfolioIndex = 0;

  String _readyCouponSnapshotText() {
    final coupons = _portfolioResults.isEmpty
        ? <_PortfolioShadow>[
            _PortfolioShadow(name: 'ANALISI SU RICHIESTA',
              picks: List<_CouponPick>.of(_results)),
          ]
        : _portfolioResults;
    final text = StringBuffer('GOALVDLINE — SCHEDINE CREATE SU RICHIESTA');
    for (final coupon in coupons) {
      if (coupon.picks.isEmpty) continue;
      text.writeln();
      text.writeln();
      text.writeln('${coupon.name} — ${coupon.picks.length} partite');
      for (var i = 0; i < coupon.picks.length; i++) {
        final pick = coupon.picks[i];
        final odd = pick.odd;
        final oddLabel = odd == null || !odd.isFinite
            ? 'quota non disponibile'
            : 'quota ${odd.toStringAsFixed(2)}';
        text.writeln('${i + 1}. ${pick.match.homeTeam} - '
            '${pick.match.awayTeam} | ${GoalVdLineMarketRelationService.displayMarket(pick.market)} | '
            '${pick.probability}% | $oddLabel');
      }
    }
    return text.toString();
  }

  Future<void> _notifyReadyAfterSaving({required int coupons}) async {
    // Freeze the completed result before an await or a new generation can
    // replace the visible portfolio. No notification without local snapshot.
    final fixtures = _results.length;
    if (fixtures == 0 || coupons == 0) return;
    final summary = _readyCouponSnapshotText();
    final saved = await const GoalVdLineReadyCouponLocalStore().save(summary);
    if (!saved) {
      debugPrint('B45 on-demand coupon: local snapshot unavailable');
      return;
    }
    final notifier = const GoalVdLineCouponReadyNotifier();
    if (!(await notifier.isEnabled())) return;
    final scheduled = await notifier.notifyReady(
      coupons: coupons,
      fixturesInPrimary: fixtures,
    );
    if (!scheduled && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'Analisi completata, ma iOS non ha programmato la notifica. '
            'Verifica il permesso e premi INVIA NOTIFICA DI PROVA '
            'nelle Impostazioni.',
          ),
        ),
      );
    }
  }

  final Map<int, MatchModel> _manualSelectedMatches = <int, MatchModel>{};

  static const double _minimumOdd = GoalVdLineQuotePolicy.minimumOdd;
  // PATCH 02F-A — CAMPIONATI + RECOVERY RAPIDA

  // Mercati ammessi nelle schedine: solo principali, Multigol e Handicap.
  // Combo avanzate, OPPURE e mercati speciali restano nell'analisi completa.
  static const List<String> _marketOrder =
      GoalVdLineCouponMarketPolicy.coreMarketOrder;

  @override
  void initState() {
    super.initState();
    _restoreDeviceLearningPreference();
    _loadMarketHistoryReadOnly();
  }

  @override
  void dispose() {
    _oddsService.dispose();
    _aiService.dispose();
    _dualEngineService.dispose();
    super.dispose();
  }

  // ============================================================
  // PROFILI
  // ============================================================
  String get _riskProfileName {
    switch (_risk) {
      case _CouponRisk.prudent:
        return 'PRUDENTE';
      case _CouponRisk.balanced:
        return 'EQUILIBRATO';
      case _CouponRisk.aggressive:
        return 'AGGRESSIVO';
    }
  }

  double get _sharedCoreRatio {
    switch (_risk) {
      case _CouponRisk.prudent:
        return 0.60;
      case _CouponRisk.balanced:
        return 0.40;
      case _CouponRisk.aggressive:
        return 0.20;
    }
  }

  // ============================================================
  // PROBABILITÀ DEI MERCATI
  // ============================================================

  Map<String, int> _markets(AnalysisResult r) {
    final markets = <String, int>{
      '1': r.homeProbability,
      'X': r.drawProbability,
      '2': r.awayProbability,
      '1X': (r.homeProbability + r.drawProbability).clamp(0, 100),
      'X2': (r.drawProbability + r.awayProbability).clamp(0, 100),
      '12': (r.homeProbability + r.awayProbability).clamp(0, 100),
      'OVER 1.5': r.over15Probability,
      'UNDER 1.5': r.under15Probability,
      'OVER 2.5': r.over25Probability,
      'UNDER 2.5': r.under25Probability,
      'GOAL': r.goalProbability,
      'NO GOAL': r.noGoalProbability,
    };

    for (final market in SmartBetMarketProbabilityService.extendedMarkets) {
      markets[market] = SmartBetMarketProbabilityService.probabilityFor(
        r,
        market,
      );
    }

    return markets;
  }

  int _bestStatisticalProbability(AnalysisResult analysis) {
    // Broad «OPPURE» union markets may reach 98-99% on almost
    // any fixture. Keep them in the full sporting market analysis,
    // but do not use them to select which leagues receive deep AI.
    return GoalVdLineCouponScreeningPolicy
        .comparableMarketProbability(analysis);
  }

  // ============================================================
  // FILTRI PROFILO
  // ============================================================
  bool _passesPrimary({required int probability, required int smartScore}) {
    final p = probability / 100.0;

    // P4 — analisi GoalVdLine sempre completa.
    // Il profilo di rischio influenza solo la costruzione del sistema.
    return p >= 0.65 && smartScore >= 50;
  }

  bool _passesAdaptive({required int probability, required int smartScore}) {
    final p = probability / 100.0;

    // Recovery controllata comune a tutti i profili.
    return p >= 0.55 && smartScore >= 40;
  }

  double _rankScore({required int probability, required int smartScore}) {
    // Ranking sportivo puro.
    //
    // Nessuna quota, probabilità implicita, edge o expected value
    // può modificare la classifica delle selezioni.
    return (probability * 0.55) + (smartScore * 0.45);
  }

  List<({String market, int probability})> _sportsMarketCandidates(
    AnalysisResult analysis,
  ) {
    final probabilities = _markets(analysis);
    final candidates = <({String market, int probability, int order})>[];

    for (var index = 0; index < _marketOrder.length; index++) {
      final market = _marketOrder[index];
      final probability = probabilities[market] ?? 0;

      if (probability <= 0) continue;

      candidates.add((market: market, probability: probability, order: index));
    }

    // Handicap di linee limitate: modelli sportivi indipendenti dalle quote.
    // Le linee ampie (es. +/-3) non entrano nella schedina principale.
    for (final candidate in GoalVdLineCouponMarketPolicy.sportingHandicaps(
      analysis,
    )) {
      if (candidate.probability <= 0) continue;
      candidates.add((
        market: candidate.market,
        probability: candidate.probability,
        order: _marketOrder.length +
            GoalVdLineCouponMarketPolicy.couponHandicapMarkets
                .indexOf(candidate.market),
      ));
    }

    // Classifica puramente sportiva.
    //
    // Prima la probabilità stimata dal modello.
    // _marketOrder interviene soltanto come spareggio deterministico.
    candidates.sort((a, b) {
      final probability = b.probability.compareTo(a.probability);
      if (probability != 0) return probability;

      return a.order.compareTo(b.order);
    });

    return candidates
        .map(
          (candidate) =>
              (market: candidate.market, probability: candidate.probability),
        )
        .toList();
  }

  _CouponPick? _bestPickForMatch({
    required _PreCandidate preliminary,
    required FixtureMarketOdds? odds,
  }) {
    // Ordine dei mercati deciso ESCLUSIVAMENTE dai dati sportivi.
    final sportsCandidates = _sportsMarketCandidates(preliminary.analysis);

    if (sportsCandidates.isEmpty) {
      return null;
    }

    final smartScore = preliminary.analysis.smartScore;

    for (final candidate in sportsCandidates) {
      final market = candidate.market;
      final rawProbability = candidate.probability;
      final probability = _livePercent(
        market,
        rawProbability,
        preliminary.match.fixtureId,
      );

      // Applichiamo il limite alla probabilità effettiva, dopo l'eventuale
      // calibrazione live; non al punteggio complessivo della partita.
      if (!GoalVdLineCouponProbabilityPolicy.accepts(
        probability: probability,
        minimumPercent: _minimumCouponProbability,
      )) {
        continue;
      }

      final primary = _passesPrimary(
        probability: probability,
        smartScore: smartScore,
      );

      final adaptive =
          !primary &&
          _passesAdaptive(probability: probability, smartScore: smartScore);

      if (!primary && !adaptive) {
        continue;
      }

      // Soltanto ora controlliamo se QUEL mercato, già ordinato
      // sportivamente, è utilizzabile nella schedina.
      final bestOdd = odds?.oddFor(market);

      // Solo al termine dell'analisi: eventuale filtro bookmaker.
      // Il feed non certifica la giocabilità sul sito italiano.
      if (bestOdd == null ||
          bestOdd.odd <= _minimumOdd ||
          (_italyScheduleOnly &&
              (!ItalyScheduleFilter.allows(preliminary.match) ||
                  !ItalianBookmakerMarketFilter.appearsInItalianMarket(
                      bestOdd.bookmakerName)))) {
        continue;
      }

      // B79: inspect ONLY the already-ranked, actually quoted candidate.
      // An anomalous handicap sign/line or a huge model-price mismatch
      // must not enter CORE. Try the next sporting candidate for the
      // SAME match without changing the sports ranking or its estimates.
      final quoteAudit = SmartBetLocalAuditor.evaluate(
        analysis: preliminary.analysis,
        market: market,
        probability: probability,
        odd: bestOdd.odd,
      );
      if (quoteAudit.isBlocked || quoteAudit.blocksMarket(market)) {
        continue;
      }

      // Value layer informativo.
      // Edge ed EV NON cambiano mercato né ranking.
      final p = probability / 100.0;
      final impliedProbability = 1.0 / bestOdd.odd;
      final edge = p - impliedProbability;
      final expectedValue = (p * bestOdd.odd) - 1.0;

      return _CouponPick(
        match: preliminary.match,
        analysis: preliminary.analysis,
        market: market,
        probability: probability,
        rawProbability: rawProbability == probability ? null : rawProbability,
        odd: bestOdd.odd,
        bookmaker: bestOdd.bookmakerName,
        edge: edge,
        expectedValue: expectedValue,
        rankScore: _rankScore(probability: probability, smartScore: smartScore),
        adaptive: adaptive,
        highHandicapAlternative: SmartBetHighHandicapAlternativeService.find(
          primaryMarket: market,
          analysis: preliminary.analysis,
          odds: odds,
          minimumProbability: math.max(65, _minimumCouponProbability),
          minimumOdd: _minimumOdd,
        ),
      );
    }

    return null;
  }

  /// Restore Diego comparison even when the bookmaker feed prevents a
  /// playable portfolio. Cap external analysis to five unique fixtures.
  Future<void> _enrichSportsOnlyWithDiego() async {
    final cap = math.min(5, _sportsOnlyPreview.length);
    for (var i = 0; i < cap; i++) {
      if (!mounted) return;
      final forecast = _sportsOnlyPreview[i];
      try {
        final dual = await _dualEngineService.attachDiego(
          match: forecast.match,
          smartBet: forecast.analysis,
          smartBetMarket: forecast.market,
          smartBetProbability: forecast.probability,
          smartBetOdd: null,
        );
        if (!mounted) return;
        _sportsOnlyPreview[i] = (
          match: forecast.match,
          analysis: forecast.analysis,
          market: forecast.market,
          probability: forecast.probability,
          dualAnalysis: dual,
        );
      } catch (error) {
        debugPrint('COUPON UNQUOTED DIEGO ERROR: $error');
      }
    }
  }

  _CouponPick? _manualPickForMatch({
    required MatchModel match,
    required AnalysisResult analysis,
    required FixtureMarketOdds? odds,
  }) {
    // In modalità manuale la partita è scelta dall'utente.
    //
    // Mostriamo quindi sempre il mercato statisticamente migliore,
    // indipendentemente dalla disponibilità o dal livello della quota.
    final sportsCandidates = _sportsMarketCandidates(analysis);

    if (sportsCandidates.isEmpty) {
      return null;
    }

    final sportsChoice = sportsCandidates.first;
    final market = sportsChoice.market;
    final rawProbability = sportsChoice.probability;
    final probability = _livePercent(market, rawProbability, match.fixtureId);

    final quote = odds?.oddFor(market);
    final odd = quote?.odd;

    final edge = odd == null || odd <= 0
        ? 0.0
        : (probability / 100.0) - (1.0 / odd);

    final expectedValue = odd == null || odd <= 0
        ? 0.0
        : ((probability / 100.0) * odd) - 1.0;

    return _CouponPick(
      match: match,
      analysis: analysis,
      market: market,
      probability: probability,
      rawProbability: rawProbability == probability ? null : rawProbability,
      odd: odd,
      bookmaker: quote?.bookmakerName ?? 'Quota non disponibile',
      edge: edge,
      expectedValue: expectedValue,
      rankScore: _rankScore(
        probability: probability,
        smartScore: analysis.smartScore,
      ),
      adaptive: false,
      auditorStatus: 'NON VERIFICATO',
      highHandicapAlternative: SmartBetHighHandicapAlternativeService.find(
        primaryMarket: market,
        analysis: analysis,
        odds: odds,
        minimumProbability: math.max(65, _minimumCouponProbability),
        minimumOdd: _minimumOdd,
      ),
    );
  }

  _CouponPick _manualAuditedPick(_CouponPick pick) {
    var status = 'NON VERIFICATO';

    final odd = pick.odd;

    if (odd != null && odd > 0) {
      final audit = SmartBetLocalAuditor.evaluate(
        analysis: pick.analysis,
        market: pick.market,
        probability: pick.probability,
        odd: odd,
      );

      if (audit.isBlocked || audit.blocksMarket(pick.market)) {
        status = 'SCONSIGLIATA';
      } else if (audit.isDoubt) {
        status = 'CON RISERVA';
      } else {
        status = 'CONFERMATA';
      }
    }

    return _CouponPick(
      match: pick.match,
      analysis: pick.analysis,
      market: pick.market,
      probability: pick.probability,
      rawProbability: pick.rawProbability,
      highHandicapAlternative: pick.highHandicapAlternative,
      odd: pick.odd,
      bookmaker: pick.bookmaker,
      edge: pick.edge,
      expectedValue: pick.expectedValue,
      rankScore: pick.rankScore,
      adaptive: pick.adaptive,
      auditorStatus: status,
      dualAnalysis: pick.dualAnalysis,
    );
  }

  bool _hasRealQuotedMarket(FixtureMarketOdds? odds) {
    if (odds == null) return false;

    for (final market in _marketOrder) {
      final quote = odds.oddFor(market);
      if (quote != null && quote.odd > _minimumOdd) {
        return true;
      }
    }

    for (final market in odds.bestByOutcome.keys) {
      if (!GoalVdLineCouponMarketPolicy.isAllowedCouponMarket(market)) {
        continue;
      }

      final quote = odds.oddFor(market);
      if (quote != null && quote.odd > _minimumOdd) {
        return true;
      }
    }

    return false;
  }

  double _preliminaryRankScore(_PreCandidate candidate) {
    // League coverage/data quality influence access to deep analysis,
    // never sporting probabilities or odds in the final coupon.
    return GoalVdLineCouponScreeningPolicy.screeningScore(
      analysis: candidate.analysis,
      match: candidate.match,
    );
  }

  int _advancedShortlistSize(int available) {
    // P4 — l'analisi è sempre quella completa.
    //
    // Il rischio scelto dall'utente non deve ridurre il numero
    // di partite analizzate né alterare lo screening sportivo.
    final desired = math.max(18, (_count * 2) + 6);
    const hardCap = 40;

    final capped = math.min(desired, hardCap);
    return math.min(available, capped);
  }

  int _presentationCompare(_CouponPick a, _CouponPick b) {
    final countryA = a.match.country.trim().toLowerCase();
    final countryB = b.match.country.trim().toLowerCase();
    final country = countryA.compareTo(countryB);
    if (country != 0) return country;

    final league = a.match.league.trim().toLowerCase().compareTo(
      b.match.league.trim().toLowerCase(),
    );
    if (league != 0) return league;

    final dateA = DateTime.tryParse(a.match.date);
    final dateB = DateTime.tryParse(b.match.date);
    if (dateA != null && dateB != null) return dateA.compareTo(dateB);

    return '${a.match.homeTeam}-${a.match.awayTeam}'.compareTo(
      '${b.match.homeTeam}-${b.match.awayTeam}',
    );
  }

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
      case _CouponPeriod.today:
        return 'Oggi';

      case _CouponPeriod.weekend:
        final dates = GoalVdLineCouponScreeningPolicy.nextWeekend(
          DateTime.now(),
        );
        return 'Fine settimana (${_shortDate(dates.first)} - '
            '${_shortDate(dates.last)})';

      case _CouponPeriod.next3Days:
        return 'Prossimi 3 giorni';

      case _CouponPeriod.custom:
        final range = _customPeriod;

        if (range == null) {
          return 'Personalizzato';
        }

        return '${_shortDate(range.start)} - ${_shortDate(range.end)}';
    }
  }

  List<DateTime> _selectedDates() {
    final today = _dateOnly(DateTime.now());

    switch (_period) {
      case _CouponPeriod.today:
        return [today];

      case _CouponPeriod.weekend:
        return GoalVdLineCouponScreeningPolicy.nextWeekend(today);

      case _CouponPeriod.next3Days:
        return List<DateTime>.generate(
          3,
          (index) => today.add(Duration(days: index)),
        );

      case _CouponPeriod.custom:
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
      helpText: 'Periodo schedina GoalVdLine',
      saveText: 'CONFERMA',
      cancelText: 'ANNULLA',
      locale: const Locale('it', 'IT'),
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
          content: Text('Per ora puoi selezionare un massimo di 7 giorni.'),
        ),
      );
      return;
    }

    setState(() {
      _period = _CouponPeriod.custom;
      _customPeriod = selected;
      _selectedCompetitionKeys.clear();
      _manualSelectedMatches.clear();
      _results.clear();
      _portfolioResults.clear();
      _selectedPortfolioIndex = 0;
      _error = null;
      _notice = null;
    });
  }

  // ============================================================
  // PARTITA NON INIZIATA
  // ============================================================

  bool _isUpcoming(MatchModel match) {
    final status = match.statusShort.trim().toUpperCase();

    // Se l'API conosce lo stato, accettiamo soltanto fixture
    // non ancora iniziate.
    //
    // FT / LIVE / HT / 1H / 2H / PST / CANC / ABD ecc.
    // non devono mai arrivare alla pipeline predittiva.
    if (status.isNotEmpty && status != 'NS') {
      return false;
    }

    try {
      final kickoff = DateTime.parse(match.date).toLocal();
      return kickoff.isAfter(DateTime.now());
    } catch (_) {
      // Fail closed: una data non interpretabile non è sicura
      // per un'analisi pre-match.
      return false;
    }
  }

  // ============================================================
  // CREA SCHEDINA
  // ============================================================

  Future<void> _analyzeManualCoupon() async {
    if (_loading) return;

    final matches = _manualSelectedMatches.values.where(_isUpcoming).toList();

    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Seleziona almeno una partita da analizzare.'),
        ),
      );
      return;
    }

    matches.sort((a, b) {
      final dateA = DateTime.tryParse(a.date);
      final dateB = DateTime.tryParse(b.date);

      if (dateA != null && dateB != null) {
        return dateA.compareTo(dateB);
      }

      return a.homeTeam.compareTo(b.homeTeam);
    });

    setState(() {
      _loading = true;
      _phase = 'manual';
      _processed = 0;
      _total = matches.length;
      _oddsProcessed = 0;
      _oddsTotal = 0;
      _errors = 0;
      _error = null;
      _notice = null;
      _results.clear();
      _portfolioResults.clear();
      _sportsOnlyPreview.clear();
      _selectedPortfolioIndex = 0;
    });

    try {
      await _prepareLiveLearning();
      final analyzed = <_CouponPick>[];
      var insufficientStatistics = 0;
      var unavailableMarkets = 0;
      var temporaryFailures = 0;

      // SmartBet viene eseguito a piccoli batch.
      // DiegoAI viene poi aggiunto in sequenza.
      const batchSize = 3;

      for (var start = 0; start < matches.length; start += batchSize) {
        final end = math.min(start + batchSize, matches.length);

        final batch = matches.sublist(start, end);

        final smartBetBatch = await Future.wait(
          batch.map((match) async {
            try {
              final cachedResult = await _analysisCache.read(match.fixtureId);

              final AnalysisResult smartBet;

              if (cachedResult != null) {
                debugPrint(
                  'SMARTBET MANUAL COUPON CACHE HIT: '
                  '${match.fixtureId}',
                );

                smartBet = cachedResult;
              } else {
                debugPrint(
                  'SMARTBET MANUAL COUPON CACHE MISS: '
                  '${match.fixtureId}',
                );

                smartBet = await _aiService.analyzeMatch(
                  match,
                  runAudit: false,
                  automaticMode: true,
                );

                if (smartBet.smartScore > 0) {
                  await _analysisCache.write(match.fixtureId, smartBet);
                }
              }

              if (smartBet.smartScore <= 0) {
                insufficientStatistics++;
                return null;
              }

              FixtureMarketOdds? odds;

              try {
                odds = await _oddsService.getFixtureMarketOdds(
                  fixtureId: match.fixtureId,
                  italianBookmakerOnly: _italyScheduleOnly,
                );
              } catch (_) {
                odds = null;
              }

              final pick = _manualPickForMatch(
                match: match,
                analysis: smartBet,
                odds: odds,
              );

              if (pick == null) {
                unavailableMarkets++;
                return null;
              }

              return _manualAuditedPick(pick);
            } catch (e) {
              temporaryFailures++;
              debugPrint(
                'SMARTBET MANUAL COUPON ERROR '
                '${match.fixtureId}: $e',
              );
              return null;
            }
          }),
        );

        final successful = smartBetBatch.whereType<_CouponPick>().toList();

        _errors += batch.length - successful.length;

        // DiegoAI: una partita alla volta sul servizio condiviso.
        for (final pick in successful) {
          try {
            final dual = await _dualEngineService.attachDiego(
              match: pick.match,
              smartBet: pick.analysis,
              smartBetMarket: pick.market,
              smartBetProbability: pick.probability,
              smartBetOdd: pick.odd,
            );

            analyzed.add(pick.withDualAnalysis(dual));
          } catch (_) {
            // Anche se Diego non fosse disponibile,
            // conserviamo comunque il risultato SmartBet.
            analyzed.add(pick);
          }
        }

        final live = List<_CouponPick>.from(analyzed)
          ..sort(_presentationCompare);

        if (!mounted) return;

        setState(() {
          _processed = end;
          _results
            ..clear()
            ..addAll(live);
        });
      }

      analyzed.sort(_presentationCompare);

      for (final item in analyzed) {
        try {
          await SmartBetAnalysisRegistrationService().registerSelection(
            match: item.match,
            smartBet: item.analysis,
            source: SmartBetAnalysisSource.aiCoupon,
            smartBetMarket: item.market,
            smartBetProbabilityPercent: item.originalProbability,
            smartBetOdd: item.odd,
            dualAnalysis: item.dualAnalysis,
          );
        } catch (e) {
          debugPrint(
            'AI COUPON HISTORY ERROR '
            '${item.match.fixtureId}|${item.market}: $e',
          );
        }
      }

      if (!mounted) return;

      final discouraged = analyzed
          .where((item) => item.auditorStatus == 'SCONSIGLIATA')
          .length;

      final reserved = analyzed
          .where((item) => item.auditorStatus == 'CON RISERVA')
          .length;

      setState(() {
        _results
          ..clear()
          ..addAll(analyzed);

        _loading = false;
        _phase = '';

        if (_results.isEmpty) {
          _error =
              'Nessuna delle ${matches.length} partite selezionate '
              'ha prodotto un pronostico utilizzabile. '
              'Dati statistici insufficienti: $insufficientStatistics. '
              'Mercati non calcolabili: $unavailableMarkets. '
              'Errori temporanei: $temporaryFailures. '
              'Non vengono inventate probabilità per colmare i dati mancanti.';
          return;
        }

        final notes = <String>[];

        if (_errors > 0) {
          notes.add('$_errors partite non hanno prodotto dati sufficienti');
        }

        if (discouraged > 0) {
          notes.add('$discouraged selezioni sono sconsigliate dall’Auditor');
        }

        if (reserved > 0) {
          notes.add('$reserved selezioni sono con riserva');
        }

        if (notes.isNotEmpty) {
          _notice = '${notes.join(' • ')}.';
        }
      });

      if (_results.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Analisi completata: ${_results.length} partite.')),
        );
        unawaited(_notifyReadyAfterSaving(coupons: 1));
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _phase = '';
        _error = _friendlyError(e);
      });
    }
  }

  Future<void> _createCoupon() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _phase = 'preliminary';
      _processed = 0;
      _total = 0;
      _oddsProcessed = 0;
      _oddsTotal = 0;
      _errors = 0;
      _error = null;
      _notice = null;
      _results.clear();
      _portfolioResults.clear();
      _selectedPortfolioIndex = 0;
      _couponFixtureCount = 0;
      _couponPreliminaryCount = 0;
      _couponDeepCount = 0;
      _couponQuotedCount = 0;
      _couponAuditRejected = 0;
      _couponQuoteDiagnostics.clear();
      _couponFixturesWithEligibleQuotes.clear();
      _couponQuoteSkippedDueToOutage = 0;
    });

    try {
      await _prepareLiveLearning();
      final all = await _loadMatchesForSelectedPeriod();
      // B70: Palinsesto Italia must filter *before* selecting 36 deep
      // analyses. Previously we screened thousands of youth/reserve and
      // obscure fixtures which later could not enter a valid coupon.
      final matches = GoalVdLineCouponScreeningPolicy.eligibleMatches(
        _applyCompetitionFilter(
          all.where((m) => m.hasTeamIds && _isUpcoming(m)).toList(),
        ),
        italianScheduleOnly: _italyScheduleOnly,
      );

      _couponFixtureCount = matches.length;
      if (!mounted) return;

      if (matches.isEmpty) {
        setState(() {
          _loading = false;
          _phase = '';
          _error = 'Non ci sono partite future disponibili nel periodo selezionato.';
        });
        return;
      }

      // Fase 1: pre-analisi locale economica. Nessuna analisi SmartBet avanzata qui.
      final maximumToScan = matches.length;
      const preliminaryBatchSize = 6;
      final preliminary = <_PreCandidate>[];

      setState(() {
        _total = maximumToScan;
      });

      for (
        var start = 0;
        start < maximumToScan;
        start += preliminaryBatchSize
      ) {
        final end = math.min(start + preliminaryBatchSize, maximumToScan);
        final batch = matches.sublist(start, end);

        final analyzed = await Future.wait(
          batch.map((match) async {
            try {
              final result = await SmartCore.analyze(match);
              final probability = _bestStatisticalProbability(result);
              if (probability <= 0) return null;

              return _PreCandidate(
                match: match,
                analysis: result,
                bestProbability: probability,
              );
            } catch (_) {
              return null;
            }
          }),
        );

        final valid = analyzed.whereType<_PreCandidate>();
        preliminary.addAll(valid);

        // Ogni partita fallita deve essere conteggiata una sola volta.
        _errors += analyzed.length - valid.length;

        if (!mounted) return;
        setState(() {
          _processed = end;
        });
      }

      _couponPreliminaryCount = preliminary.length;
      preliminary.sort((a, b) {
        final rank = _preliminaryRankScore(
          b,
        ).compareTo(_preliminaryRankScore(a));

        if (rank != 0) return rank;

        final probability = b.bestProbability.compareTo(a.bestProbability);
        if (probability != 0) return probability;

        final smart = b.analysis.smartScore.compareTo(a.analysis.smartScore);
        if (smart != 0) return smart;

        // Il peso del campionato resta soltanto un ultimo spareggio.
        // Non decide più quali partite vengono analizzate.
        return b.match.aiWeight.compareTo(a.match.aiWeight);
      });

      if (preliminary.isEmpty) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _phase = '';
          _error =
              'GoalVdLine non ha trovato partite con dati statistici sufficienti.';
        });
        return;
      }

      // Fase 2: shortlist sportiva PRIMA delle quote.
      //
      // Le candidate che accedono all'analisi avanzata vengono scelte
      // esclusivamente dal ranking statistico preliminare.
      // La disponibilità o il valore della quota NON può più impedirne
      // l'accesso all'analisi AI.
      final advancedCount = _advancedShortlistSize(preliminary.length);

      final advancedShortlist = GoalVdLineCouponScreeningPolicy.diversifiedTop(
        preliminary,
        limit: advancedCount,
        leagueIdOf: (candidate) => candidate.match.leagueId,
        leagueNameOf: (candidate) => candidate.match.league,
        countryOf: (candidate) => candidate.match.country,
      );

      final reservePreliminary = preliminary
          .skip(advancedShortlist.length)
          .toList();

      final quoteCache = <int, FixtureMarketOdds?>{};

      final audited = <_PreCandidate>[];
      var auditRejected = 0;
      var localAdvancedFallback = false;

      const aiBatchSize = 2;

      if (!mounted) return;
      setState(() {
        _phase = 'advanced';
        _oddsProcessed = 0;
        _oddsTotal = advancedShortlist.length;
      });

      var completedAdvanced = 0;

      for (
        var start = 0;
        start < advancedShortlist.length;
        start += aiBatchSize
      ) {
        final end = math.min(start + aiBatchSize, advancedShortlist.length);
        final batch = advancedShortlist.sublist(start, end);

        final advanced = await Future.wait(
          batch.map((candidate) async {
            try {
              final cachedResult = await _analysisCache.read(
                candidate.match.fixtureId,
              );

              final AnalysisResult result;

              if (cachedResult != null) {
                debugPrint(
                  'SMARTBET COUPON CACHE HIT: '
                  '${candidate.match.fixtureId}',
                );

                result = cachedResult;
              } else {
                debugPrint(
                  'SMARTBET COUPON CACHE MISS: '
                  '${candidate.match.fixtureId}',
                );

                result = await _aiService.analyzeMatch(
                  candidate.match,
                  runAudit: false,
                  automaticMode: true,
                );

                if (result.smartScore > 0) {
                  await _analysisCache.write(candidate.match.fixtureId, result);
                }
              }

              if (result.smartScore <= 0) {
                _errors++;
                return null;
              }

              return _PreCandidate(
                match: candidate.match,
                analysis: result,
                bestProbability: _bestStatisticalProbability(result),
              );
            } catch (_) {
              return null;
            } finally {
              completedAdvanced++;
              if (mounted) {
                setState(() {
                  _oddsProcessed = math.min(completedAdvanced, _oddsTotal);
                });
              }
            }
          }),
        );

        audited.addAll(advanced.whereType<_PreCandidate>());
        if (!mounted) return;
      }

      if (audited.isEmpty) {
        // Le candidate hanno già superato:
        // - presenza ID
        // - SmartCore locale
        // - controllo statistico
        // - presenza quote reali
        //
        // Se il servizio AI avanzato fallisce temporaneamente,
        // NON buttiamo via candidate già valide.
        //
        // Continuiamo con l'analisi locale e lasciamo comunque
        // all'Auditor finale il controllo di qualità.
        localAdvancedFallback = true;

        audited.addAll(advancedShortlist);

        if (!mounted) return;

        setState(() {
          _notice =
              'Analisi avanzata temporaneamente non disponibile. '
              'GoalVdLine continua con analisi statistica locale, '
              'quote reali e controlli di qualità.';
        });
      }

      _couponDeepCount = audited.length;
      audited.sort((a, b) {
        final probability = b.bestProbability.compareTo(a.bestProbability);
        if (probability != 0) return probability;
        return b.analysis.smartScore.compareTo(a.analysis.smartScore);
      });

      // Preserve the model's sporting forecast even if no bookmaker quotes
      // it. These records are READ-ONLY and never enter _results/portfolio.
      final preview = <_SportsPreview>[];
      for (final item in audited) {
        final markets = _sportsMarketCandidates(item.analysis);
        if (markets.isEmpty) continue;
        // Read-only previews must not all look 99% reliable just because a
        // broad «OPPURE» union market is easy to satisfy. Show the best
        // ordinary sporting market; OR alternatives stay in the expandable
        // motor analysis and remain eligible only with real bookmaker odds.
        final top = markets.firstWhere(
          (candidate) => !SmartBetMarketProbabilityService.orMarkets
              .contains(candidate.market),
          orElse: () => markets.first,
        );
        final percent = _livePercent(
          top.market, top.probability, item.match.fixtureId,
        );
        if (percent <= 0 || percent > 100) continue;
        preview.add((
          match: item.match, analysis: item.analysis,
          market: top.market, probability: percent, dualAnalysis: null,
        ));
      }
      if (!mounted) return;
      setState(() {
        _sportsOnlyPreview
          ..clear()
          ..addAll(preview
              .where((item) => item.probability >= _minimumCouponProbability)
              .take(_advancedShortlistSize(preview.length)));
      });

      // Fase 4: quote soltanto DOPO l'analisi avanzata.
      //
      // Controlliamo tutte le candidate avanzate e una riserva limitata.
      // Le quote servono da questo punto in avanti per fattibilità/value,
      // non per decidere chi merita l'analisi avanzata.
      final reserveQuoteLimit = math.min(
        reservePreliminary.length,
        math.max(_count * 2, 10),
      );

      final reserveQuoteProbe = reservePreliminary
          .take(reserveQuoteLimit)
          .toList();

      final quoteCandidates = <_PreCandidate>[...audited, ...reserveQuoteProbe];

      // Combinazioni interroga le quote in sequenza. Riduciamo il burst
      // della schedina per non amplificare eventuali limiti del provider.
      const quoteBatchSize = 2;
      var consecutiveSystemicFailures = 0;

      if (!mounted) return;

      setState(() {
        _phase = 'odds';
        _oddsProcessed = 0;
        _oddsTotal = quoteCandidates.length;
      });

      for (
        var start = 0;
        start < quoteCandidates.length;
        start += quoteBatchSize
      ) {
        final end = math.min(start + quoteBatchSize, quoteCandidates.length);
        final batch = quoteCandidates.sublist(start, end);

        await Future.wait(
          batch.map((candidate) async {
            try {
              final odds = await _oddsService.getFixtureMarketOdds(
                fixtureId: candidate.match.fixtureId,
                italianBookmakerOnly: _italyScheduleOnly,
              );

              _recordCouponOddsLookup(candidate.match.fixtureId, odds);
              if (_hasRealQuotedMarket(odds)) {
                quoteCache[candidate.match.fixtureId] = odds;
              }
            } catch (_) {
              _errors++;
            }
          }),
        );

        if (!mounted) return;

        setState(() {
          _oddsProcessed = end;
        });

        // A missing quote is not an outage. Stop only when all lookups
        // across consecutive whole batches have systemic errors.
        final batchDiagnostics = [
          for (final candidate in batch)
            if (_couponQuoteDiagnostics[candidate.match.fixtureId] != null)
              _couponQuoteDiagnostics[candidate.match.fixtureId]!,
        ];
        consecutiveSystemicFailures =
            GoalVdLineOddsScanGuard.fullOutageBatch(batchDiagnostics)
                ? consecutiveSystemicFailures + 1
                : 0;
        if (GoalVdLineOddsScanGuard.stopAfterBatch(
          diagnostics: batchDiagnostics,
          consecutiveFailedBatches: consecutiveSystemicFailures,
        )) {
          _couponQuoteSkippedDueToOutage = quoteCandidates.length - end;
          debugPrint(
            'GOALVDLINE ODDS SCAN: stopped after '
            '$end attempted fixtures; '
            '$_couponQuoteSkippedDueToOutage skipped due to systematic errors',
          );
          break;
        }
      }

      final reserveQuoted = reserveQuoteProbe
          .where(
            (candidate) => quoteCache.containsKey(candidate.match.fixtureId),
          )
          .toList();

      // P19B1B STAGE1: non interrompere il recupero
      // quando le prime candidate non hanno quote valide.

      final qualified = <_CouponPick>[];

      if (!mounted) return;
      setState(() {
        _phase = 'selection';
        _oddsProcessed = 0;
        _oddsTotal = audited.length;
      });

      for (var index = 0; index < audited.length; index++) {
        final candidate = audited[index];
        final pick = _bestPickForMatch(
          preliminary: candidate,
          odds: quoteCache[candidate.match.fixtureId],
        );

        if (pick != null) qualified.add(pick);

        if (!mounted) return;
        final liveSelected = _liveSelectionSnapshot(qualified);
        setState(() {
          _oddsProcessed = index + 1;
          _results
            ..clear()
            ..addAll(liveSelected);
        });
      }

      // Recovery quote-first: solo riserve già quotate.
      if (qualified.length < _count && reserveQuoted.isNotEmpty) {
        if (!mounted) return;

        setState(() {
          _phase = 'recovery';
          _oddsProcessed = 0;
          _oddsTotal = reserveQuoted.length;
        });

        const recoveryBatchSize = 2;

        for (
          var start = 0;
          start < reserveQuoted.length && qualified.length < _count;
          start += recoveryBatchSize
        ) {
          final end = math.min(start + recoveryBatchSize, reserveQuoted.length);
          final batch = reserveQuoted.sublist(start, end);

          final recovered = await Future.wait(
            batch.map((candidate) async {
              if (localAdvancedFallback) {
                return _bestPickForMatch(
                  preliminary: candidate,
                  odds: quoteCache[candidate.match.fixtureId],
                );
              }

              try {
                final cachedResult = await _analysisCache.read(
                  candidate.match.fixtureId,
                );

                final AnalysisResult result;

                if (cachedResult != null) {
                  debugPrint(
                    'SMARTBET COUPON RECOVERY CACHE HIT: '
                    '${candidate.match.fixtureId}',
                  );

                  result = cachedResult;
                } else {
                  debugPrint(
                    'SMARTBET COUPON RECOVERY CACHE MISS: '
                    '${candidate.match.fixtureId}',
                  );

                  result = await _aiService.analyzeMatch(
                    candidate.match,
                    runAudit: false,
                    automaticMode: true,
                  );

                  if (result.smartScore > 0) {
                    await _analysisCache.write(
                      candidate.match.fixtureId,
                      result,
                    );
                  }
                }

                if (result.smartScore <= 0) return null;

                final recoveryCandidate = _PreCandidate(
                  match: candidate.match,
                  analysis: result,
                  bestProbability: _bestStatisticalProbability(result),
                );

                return _bestPickForMatch(
                  preliminary: recoveryCandidate,
                  odds: quoteCache[candidate.match.fixtureId],
                );
              } catch (_) {
                _errors++;
                return null;
              }
            }),
          );

          for (final pick in recovered) {
            if (pick == null) continue;
            if (qualified.any(
              (existing) => existing.match.fixtureId == pick.match.fixtureId,
            )) {
              continue;
            }
            qualified.add(pick);
          }

          if (!mounted) return;
          final liveSelected = _liveSelectionSnapshot(qualified);
          setState(() {
            _oddsProcessed = end;
            _results
              ..clear()
              ..addAll(liveSelected);
          });
        }
      }

      _couponQuotedCount = qualified.length;
      // v1.2.1 — Ranking sportivo Reliability-first.
      //
      // Nessuna quota, edge o EV entra in questo ordinamento.
      // L'Auditor resta uno strato successivo di fattibilità.
      qualified.sort(_reliabilityRankingCompare);

      // v1.2.1 — confronto shadow:
      // mostra cosa cambierebbe ordinando per Reliability,
      // senza modificare la schedina reale.
      _logReliabilityRankingShadow(qualified);

      // Verifica locale finale di fattibilità:
      // controlla prima SOLO le vere finaliste.
      // Le riserve vengono auditate soltanto se una finalista viene bloccata.
      final feasible = <_CouponPick>[];

      // PORTFOLIO P2
      //
      // Non ci fermiamo più alle sole _count finaliste.
      // Auditiamo un pool più ampio da riutilizzare nella fase
      // successiva per costruire più schedine coordinate.
      //
      // 3 eventi  -> fino a 11 candidate validate
      // 5 eventi  -> fino a 13 candidate validate
      // 7 eventi  -> fino a 15 candidate validate
      // 10 eventi -> fino a 20 candidate validate
      // 15 eventi -> fino a 30 candidate validate
      //
      // Il valore viene comunque limitato alla quantità reale
      // di candidate qualificate disponibili.
      final portfolioAuditTarget = math.min(
        qualified.length,
        math.max(_count + 8, _count * 2),
      );

      final finalists = qualified.take(portfolioAuditTarget).toList();
      final reserves = qualified.skip(portfolioAuditTarget).toList();

      if (finalists.isNotEmpty) {
        if (!mounted) return;

        setState(() {
          _phase = 'audit';
          _oddsProcessed = 0;
          _oddsTotal = finalists.length;
        });

        final checkedFinalists = await Future.wait(
          finalists.map((pick) async {
            final audit = SmartBetLocalAuditor.evaluate(
              analysis: pick.analysis,
              market: pick.market,
              probability: pick.probability,
              odd: pick.odd ?? 0.0,
            );

            if (audit.isBlocked || audit.blocksMarket(pick.market)) {
              auditRejected++;
              return null;
            }

            return _CouponPick(
              match: pick.match,
              analysis: pick.analysis,
              market: pick.market,
              probability: pick.probability,
              rawProbability: pick.rawProbability,
      highHandicapAlternative: pick.highHandicapAlternative,
              odd: pick.odd,
              bookmaker: pick.bookmaker,
              edge: pick.edge,
              expectedValue: pick.expectedValue,
              rankScore: pick.rankScore,
              adaptive: pick.adaptive,
              auditorStatus: audit.isDoubt ? 'CON RISERVA' : 'CONFERMATA',
            );
          }),
        );

        feasible.addAll(checkedFinalists.whereType<_CouponPick>());

        if (!mounted) return;

        setState(() {
          _oddsProcessed = finalists.length;
        });

        var reserveIndex = 0;

        while (feasible.length < portfolioAuditTarget &&
            reserveIndex < reserves.length) {
          final pick = reserves[reserveIndex++];
          final audit = SmartBetLocalAuditor.evaluate(
            analysis: pick.analysis,
            market: pick.market,
            probability: pick.probability,
            odd: pick.odd ?? 0.0,
          );

          if (!mounted) return;

          setState(() {
            _oddsTotal = finalists.length + reserveIndex;
            _oddsProcessed = finalists.length + reserveIndex;
          });

          if (audit.isBlocked || audit.blocksMarket(pick.market)) {
            auditRejected++;
            continue;
          }

          feasible.add(
            _CouponPick(
              match: pick.match,
              analysis: pick.analysis,
              market: pick.market,
              probability: pick.probability,
              rawProbability: pick.rawProbability,
      highHandicapAlternative: pick.highHandicapAlternative,
              odd: pick.odd,
              bookmaker: pick.bookmaker,
              edge: pick.edge,
              expectedValue: pick.expectedValue,
              rankScore: pick.rankScore,
              adaptive: pick.adaptive,
              auditorStatus: audit.isDoubt ? 'CON RISERVA' : 'CONFERMATA',
            ),
          );
        }
      }

      // P19B1B STAGE2 POST AUDITOR
      // Cerca altre partite soltanto se gli eventi validati
      // non raggiungono ancora il numero richiesto.
      // P19B3A PORTFOLIO RECOVERY
      // Per 15 eventi cerca fino a 23 candidate valide.
      final portfolioRecoveryTarget = math.min(_count * 2, _count + 8);

      if (feasible.length < portfolioRecoveryTarget) {
        final recoveryScanLimit = math.max(_count * 3, 20);

        final remaining = reservePreliminary.take(recoveryScanLimit).toList();

        final previouslyProbedIds = reserveQuoteProbe
            .map((candidate) => candidate.match.fixtureId)
            .toSet();

        if (remaining.isNotEmpty) {
          if (!mounted) return;

          setState(() {
            _phase = 'recovery';
            _oddsProcessed = 0;
            _oddsTotal = remaining.length;
          });

          final usedFixtures = feasible
              .map((pick) => pick.match.fixtureId)
              .toSet();

          var examined = 0;

          for (final candidate in remaining) {
            if (!mounted) return;
            if (feasible.length >= portfolioRecoveryTarget) break;

            examined++;

            try {
              final fixtureId = candidate.match.fixtureId;

              if (usedFixtures.contains(fixtureId)) {
                continue;
              }

              if (previouslyProbedIds.contains(fixtureId) &&
                  !quoteCache.containsKey(fixtureId)) {
                continue;
              }

              // Prima l'analisi sportiva.
              final AnalysisResult analysis;

              if (localAdvancedFallback) {
                analysis = candidate.analysis;
              } else {
                final cached = await _analysisCache.read(fixtureId);

                if (cached != null) {
                  analysis = cached;
                } else {
                  analysis = await _aiService.analyzeMatch(
                    candidate.match,
                    runAudit: false,
                    automaticMode: true,
                  );

                  if (analysis.smartScore > 0) {
                    await _analysisCache.write(fixtureId, analysis);
                  }
                }
              }

              if (analysis.smartScore <= 0) continue;

              final advanced = _PreCandidate(
                match: candidate.match,
                analysis: analysis,
                bestProbability: _bestStatisticalProbability(analysis),
              );

              // Soltanto adesso intervengono le quote reali.
              final odds =
                  quoteCache[fixtureId] ??
                  await _oddsService.getFixtureMarketOdds(
                    fixtureId: fixtureId,
                    italianBookmakerOnly: _italyScheduleOnly,
                  );

              _recordCouponOddsLookup(fixtureId, odds);
              if (!_hasRealQuotedMarket(odds)) continue;

              // La funzione prova i mercati in ordine
              // sportivo, scartando quelli senza quota >= 1,20.
              final pick = _bestPickForMatch(preliminary: advanced, odds: odds);

              if (pick == null) continue;

              // Nessuna riserva entra senza Auditor.
              final audit = SmartBetLocalAuditor.evaluate(
                analysis: pick.analysis,
                market: pick.market,
                probability: pick.probability,
                odd: pick.odd ?? 0.0,
              );

              if (audit.isBlocked || audit.blocksMarket(pick.market)) {
                auditRejected++;
                continue;
              }

              feasible.add(
                _CouponPick(
                  match: pick.match,
                  analysis: pick.analysis,
                  market: pick.market,
                  probability: pick.probability,
                  rawProbability: pick.rawProbability,
      highHandicapAlternative: pick.highHandicapAlternative,
                  odd: pick.odd,
                  bookmaker: pick.bookmaker,
                  edge: pick.edge,
                  expectedValue: pick.expectedValue,
                  rankScore: pick.rankScore,
                  adaptive: pick.adaptive,
                  auditorStatus: audit.isDoubt ? 'CON RISERVA' : 'CONFERMATA',
                ),
              );

              usedFixtures.add(fixtureId);
              quoteCache[fixtureId] = odds;
            } catch (error) {
              _errors++;
              debugPrint('GOALVDLINE P19B1B $error');
            } finally {
              if (mounted) {
                final current = _liveSelectionSnapshot(feasible);

                setState(() {
                  _oddsProcessed = examined;
                  _results
                    ..clear()
                    ..addAll(current);
                });
              }
            }
          }

          debugPrint(
            'GOALVDLINE P19B1B: '
            '${feasible.length}/$_count eventi validati; '
            '$examined riserve supplementari esaminate.',
          );
        }
      }

      debugPrint('');
      debugPrint('========================================');
      debugPrint('GOALVDLINE PORTFOLIO POOL — P2');
      debugPrint('========================================');
      debugPrint(
        'Richieste: $_count | '
        'Qualified: ${qualified.length} | '
        'Target audit: $portfolioAuditTarget | '
        'Validate: ${feasible.length}',
      );

      for (var index = 0; index < feasible.length; index++) {
        final item = feasible[index];

        debugPrint(
          '${index + 1}. '
          '${item.match.homeTeam} - ${item.match.awayTeam} '
          '| ${item.market} '
          '| P ${item.probability} '
          '| REL ${item.reliabilityScore ?? -1} '
          '| SCORE ${item.rankScore.toStringAsFixed(1)} '
          '| AUDIT ${item.auditorStatus}',
        );
      }

      debugPrint('========================================');

      // P3B — PORTFOLIO ATTIVO
      //
      // Le cinque schedine vengono costruite sullo stesso pool già
      // analizzato e auditato. Nessuna nuova analisi SmartBet viene
      // eseguita per creare le varianti.
      // Seconda verifica sul pool usato per CORE e alternative: eventuali
      // selezioni di recupero non possono aggirare la soglia impostata.
      if (!mounted) return;
      setState(() => _phase = 'portfolio');
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 250),
        onTimeout: () {},
      );
      if (!mounted) return;
      final portfolioTimer = Stopwatch()..start();
      final safeFeasible = GoalVdLineCouponProbabilityPolicy.filter(
        feasible,
        probabilityOf: (pick) => pick.probability,
        minimumPercent: _minimumCouponProbability,
      );
      final portfolio = _buildPortfolioShadow(safeFeasible);
      _logPortfolioShadow(portfolio);
      debugPrint('B83 portfolio: ${portfolioTimer.elapsedMilliseconds} ms');

      if (portfolio.isEmpty) {
        setState(() => _phase = 'diegoFallback');
        await _enrichSportsOnlyWithDiego();
        if (!mounted) return;

        setState(() {
          _portfolioResults.clear();
          _selectedPortfolioIndex = 0;
          _results.clear();
          _loading = false;
          _phase = '';
          _couponAuditRejected = auditRejected;
          _error = _couponNoOddsExplanation;
        });

        return;
      }

      // ------------------------------------------------------------
      // DIEGO DEDUPLICATO
      // ------------------------------------------------------------
      //
      // Ogni fixture può comparire in più schedine.
      // Diego viene quindi calcolato una sola volta per partita,
      // poi lo stesso risultato viene riutilizzato in tutte le varianti.
      final uniqueByFixture = <int, _CouponPick>{};

      for (final coupon in portfolio) {
        for (final item in coupon.picks) {
          uniqueByFixture.putIfAbsent(item.match.fixtureId, () => item);
        }
      }

      debugPrint('');
      debugPrint('========================================');
      debugPrint('GOALVDLINE PORTFOLIO — DIEGO DEDUP');
      debugPrint('========================================');
      debugPrint(
        '${portfolio.length} schedine | '
        '${portfolio.expand((e) => e.picks).length} posti totali | '
        '${uniqueByFixture.length} fixture uniche da elaborare',
      );

      final enrichedByFixture = <int, _CouponPick>{};
      final diegoTimer = Stopwatch()..start();
      if (!mounted) return;
      setState(() {
        _phase = 'diego';
        _oddsProcessed = 0;
        _oddsTotal = uniqueByFixture.length;
      });

      for (final item in uniqueByFixture.values) {
        if (!mounted) return;
        try {
          final dual = await _dualEngineService.attachDiego(
            match: item.match,
            smartBet: item.analysis,
            smartBetMarket: item.market,
            smartBetProbability: item.probability,
            smartBetOdd: item.odd,
          );

          enrichedByFixture[item.match.fixtureId] = item.withDualAnalysis(dual);
        } catch (e) {
          // SmartBet resta valido anche se Diego non è disponibile.
          debugPrint(
            'PORTFOLIO DIEGO ERROR '
            '${item.match.fixtureId}: $e',
          );

          enrichedByFixture[item.match.fixtureId] = item;
        }
        if (!mounted) return;
        setState(() => _oddsProcessed++);
      }
      debugPrint('B83 Diego: ${diegoTimer.elapsedMilliseconds} ms');

      final enrichedPortfolio = portfolio.map((coupon) {
        final picks = coupon.picks.map((item) {
          return enrichedByFixture[item.match.fixtureId] ?? item;
        }).toList()..sort(_presentationCompare);

        return _PortfolioShadow(name: coupon.name, picks: picks);
      }).toList();

      final historyTimer = Stopwatch()..start();
      if (!mounted) return;
      setState(() {
        _phase = 'history';
        _oddsProcessed = 0;
        _oddsTotal = enrichedByFixture.length;
      });
      for (final item in enrichedByFixture.values) {
        if (!mounted) return;
        try {
          await SmartBetAnalysisRegistrationService().registerSelection(
            match: item.match,
            smartBet: item.analysis,
            source: SmartBetAnalysisSource.aiCoupon,
            smartBetMarket: item.market,
            smartBetProbabilityPercent: item.originalProbability,
            smartBetOdd: item.odd,
            dualAnalysis: item.dualAnalysis,
          );
        } catch (e) {
          debugPrint(
            'AI PORTFOLIO HISTORY ERROR '
            '${item.match.fixtureId}|${item.market}: $e',
          );
        }
        if (!mounted) return;
        setState(() => _oddsProcessed++);
      }
      debugPrint('B83 history: ${historyTimer.elapsedMilliseconds} ms');

      final firstPortfolio = enrichedPortfolio.first;

      // Manteniamo il Reliability log sulla prima schedina,
      // ora corrispondente alla CORE.
      _logReliabilityShadow(firstPortfolio.picks);

      final adaptiveCount = firstPortfolio.picks
          .where((e) => e.adaptive)
          .length;

      final incompletePortfolios = enrichedPortfolio
          .where((coupon) => coupon.picks.length < _count)
          .length;

      if (!mounted) return;

      setState(() {
        _portfolioResults
          ..clear()
          ..addAll(enrichedPortfolio);

        _selectedPortfolioIndex = 0;

        // _results è sempre la schedina attualmente visualizzata.
        _results
          ..clear()
          ..addAll(firstPortfolio.picks);

        _loading = false;
        _phase = '';
        _couponAuditRejected = auditRejected;

        if (_results.isEmpty) {
          _error = _aiService.aiServiceUnavailable
              ? _aiService.aiServiceUnavailableMessage
              : 'GoalVdLine non ha trovato selezioni con quota disponibile '
                    'di almeno 1.20 che abbiano superato i controlli di qualità.';
        } else if (incompletePortfolios > 0) {
          final prefix = incompletePortfolios == 1
              ? 'Una schedina del portfolio contiene'
              : '$incompletePortfolios schedine del portfolio contengono';
          _notice =
              '$prefix meno di $_count eventi: GoalVdLine non forza '
              'selezioni deboli.'
              '${auditRejected > 0 ? ' L’Auditor ha escluso $auditRejected candidate.' : ''}';
        } else if (adaptiveCount > 0 || auditRejected > 0) {
          final parts = <String>[];

          if (adaptiveCount > 0) {
            parts.add('$adaptiveCount selezioni usano criteri adattivi');
          }

          if (auditRejected > 0) {
            parts.add('l’Auditor ha escluso $auditRejected candidate');
          }

          _notice =
              '${parts.join(' • ')}. '
              'Sistema $_riskProfileName di ${_portfolioResults.length} schedine creato. '
              'Quota reale richiesta: superiore a 1,20.';
        } else {
          _notice =
              'Sistema GoalVdLine $_riskProfileName creato: '
              '${_portfolioResults.length} schedine coordinate '
              'dalla stessa analisi.';
        }
      });

      // Show completion only after the final audited portfolio is ready.
      // Local notifications are optional and do not start a server job.
      if (_portfolioResults.isNotEmpty && _results.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(
            'Schedine AI pronte: ${_portfolioResults.length}. '
            'Partite nella principale: ${_results.length}.',
          )),
        );
        unawaited(_notifyReadyAfterSaving(
          coupons: _portfolioResults.length,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _phase = '';
        _error = _friendlyError(e);
      });
    }
  }

  // ============================================================
  // ERRORI
  // ============================================================

  String _friendlyError(Object error) {
    final text = error.toString().toLowerCase();

    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection reset')) {
      return 'Impossibile collegarsi al servizio dati. '
          'Controlla la connessione e riprova.';
    }

    if (text.contains('timeout')) {
      return 'Il servizio sta impiegando troppo tempo. Riprova tra poco.';
    }

    if (text.contains('429') || text.contains('rate limit')) {
      return 'Il servizio è temporaneamente occupato. Riprova tra poco.';
    }

    return 'Si è verificato un problema durante la creazione della schedina.';
  }

  int _reliabilityRankingCompare(_CouponPick a, _CouponPick b) {
    final reliabilityA = a.reliabilityScore;
    final reliabilityB = b.reliabilityScore;

    // Quando entrambi hanno Reliability reale, questa è il
    // criterio sportivo principale.
    if (reliabilityA != null && reliabilityB != null) {
      final reliability = reliabilityB.compareTo(reliabilityA);
      if (reliability != 0) return reliability;

      final probability = b.probability.compareTo(a.probability);
      if (probability != 0) return probability;

      final smartScore = b.analysis.smartScore.compareTo(a.analysis.smartScore);
      if (smartScore != 0) return smartScore;

      final oldScore = b.rankScore.compareTo(a.rankScore);
      if (oldScore != 0) return oldScore;

      return a.match.fixtureId.compareTo(b.match.fixtureId);
    }

    // Una Reliability misurata viene preferita a una candidata
    // la cui affidabilità è N/D.
    if (reliabilityA != null) return -1;
    if (reliabilityB != null) return 1;

    // Se Reliability non è disponibile per entrambe, manteniamo
    // il comportamento precedente come fallback sicuro.
    final oldScore = b.rankScore.compareTo(a.rankScore);
    if (oldScore != 0) return oldScore;

    final probability = b.probability.compareTo(a.probability);
    if (probability != 0) return probability;

    final smartScore = b.analysis.smartScore.compareTo(a.analysis.smartScore);
    if (smartScore != 0) return smartScore;

    return a.match.fixtureId.compareTo(b.match.fixtureId);
  }

  List<_CouponPick> _portfolioVariantTake(
    Iterable<_CouponPick> source,
    int limit, {
    Iterable<_CouponPick> seed = const <_CouponPick>[],
    Set<int> avoidFixtures = const <int>{},
  }) {
    final result = <_CouponPick>[];
    final fixtures = <int>{};

    // Le CORE vengono inserite per prime.
    for (final item in seed) {
      if (result.length >= limit) break;

      if (fixtures.add(item.match.fixtureId)) {
        result.add(item);
      }
    }

    // Primo passaggio:
    // preferiamo partite non presenti nelle schedine da evitare.
    for (final item in source) {
      if (result.length >= limit) break;

      if (avoidFixtures.contains(item.match.fixtureId)) {
        continue;
      }

      if (fixtures.add(item.match.fixtureId)) {
        result.add(item);
      }
    }

    // Secondo passaggio:
    // se il pool realmente valido non basta, riutilizziamo candidate
    // già presenti altrove. Non introduciamo però nuove candidate deboli:
    // source è già stato filtrato prima della costruzione del portfolio.
    for (final item in source) {
      if (result.length >= limit) break;

      if (fixtures.add(item.match.fixtureId)) {
        result.add(item);
      }
    }

    return result;
  }

  int _portfolioReliability(_CouponPick item) {
    return item.reliabilityScore ??
        ((item.probability * 0.55) + (item.analysis.smartScore * 0.45)).round();
  }

  Set<int> _portfolioNonCoreFixtures(
    List<_CouponPick> coupon,
    Set<int> sharedCoreFixtures,
  ) {
    return coupon
        .where((item) => !sharedCoreFixtures.contains(item.match.fixtureId))
        .map((item) => item.match.fixtureId)
        .toSet();
  }

  List<_PortfolioShadow> _buildPortfolioShadow(List<_CouponPick> source) {
    if (source.isEmpty) {
      return const <_PortfolioShadow>[];
    }

    // PORTFOLIO P3A.1
    //
    // Diversificare non deve abbassare la qualita sportiva.
    // Nessun filtro EV/edge: le quote sono gia state verificate
    // durante la selezione iniziale dei pronostici.
    final eligible = List<_CouponPick>.of(source);

    if (eligible.isEmpty) {
      return const <_PortfolioShadow>[];
    }

    final reliabilityRanked = List<_CouponPick>.of(eligible)
      ..sort(_reliabilityRankingCompare);

    // CORE condivise:
    // la quantità dipende dal profilo del sistema.
    //
    // PRUDENTE    -> circa 60%
    // EQUILIBRATO -> circa 40%
    // AGGRESSIVO  -> circa 20%
    //
    // Le CORE vengono sempre scelte dal ranking Reliability.
    final sharedCoreCount = math.min(
      reliabilityRanked.length,
      math.max(1, (_count * _sharedCoreRatio).ceil()),
    );

    debugPrint(
      'SISTEMA RISCHIO: $_riskProfileName | '
      'CORE condivise: $sharedCoreCount/$_count | '
      'ratio ${(_sharedCoreRatio * 100).round()}%',
    );

    final sharedCore = _portfolioVariantTake(
      reliabilityRanked,
      sharedCoreCount,
    );

    final sharedCoreFixtures = sharedCore
        .map((item) => item.match.fixtureId)
        .toSet();

    // ============================================================
    // 1. CORE
    // ============================================================
    //
    // Riferimento principale:
    // Reliability -> probabilità -> Smart Score -> ranking storico.
    final coreCoupon = _portfolioVariantTake(reliabilityRanked, _count);

    final coreAlternatives = _portfolioNonCoreFixtures(
      coreCoupon,
      sharedCoreFixtures,
    );

    // ============================================================
    // 2. PROBABILITÀ
    // ============================================================
    //
    // Mantiene soltanto le CORE obbligatorie e privilegia
    // probabilità assoluta + Reliability.
    //
    // Prima prova a NON utilizzare le altre partite della CORE.
    final probabilityRanked = List<_CouponPick>.of(eligible)
      ..sort((a, b) {
        final probability = b.probability.compareTo(a.probability);
        if (probability != 0) return probability;

        final reliability = _portfolioReliability(
          b,
        ).compareTo(_portfolioReliability(a));
        if (reliability != 0) return reliability;

        return b.rankScore.compareTo(a.rankScore);
      });

    final probabilityCoupon = _portfolioVariantTake(
      probabilityRanked,
      _count,
      seed: sharedCore,
      avoidFixtures: coreAlternatives,
    );

    final probabilityAlternatives = _portfolioNonCoreFixtures(
      probabilityCoupon,
      sharedCoreFixtures,
    );

    // ============================================================
    // 3. EQUILIBRIO
    // ============================================================
    //
    // Usa il ranking complessivo GoalVdLine come criterio principale,
    // ma cerca prima candidate non già utilizzate nelle parti
    // non-CORE delle prime due schedine.
    final balanceRanked = List<_CouponPick>.of(eligible)
      ..sort((a, b) {
        final score = b.rankScore.compareTo(a.rankScore);
        if (score != 0) return score;

        final reliability = _portfolioReliability(
          b,
        ).compareTo(_portfolioReliability(a));
        if (reliability != 0) return reliability;

        return b.probability.compareTo(a.probability);
      });

    final balanceAvoid = <int>{...coreAlternatives, ...probabilityAlternatives};

    final balanceCoupon = _portfolioVariantTake(
      balanceRanked,
      _count,
      seed: sharedCore,
      avoidFixtures: balanceAvoid,
    );

    final balanceAlternatives = _portfolioNonCoreFixtures(
      balanceCoupon,
      sharedCoreFixtures,
    );

    // ============================================================
    // 4. VALUE
    // ============================================================
    //
    // Variante storicamente chiamata VALUE.
    // Ora ordina soltanto per qualita e probabilita sportive.
    final valueRanked = List<_CouponPick>.of(eligible)
      ..sort((a, b) {
        // Priorita alla qualita sportiva.
        // Le quote non intervengono nemmeno negli spareggi.
        final score = b.analysis.smartScore.compareTo(a.analysis.smartScore);
        if (score != 0) return score;

        final probability = b.probability.compareTo(a.probability);
        if (probability != 0) return probability;

        final reliability = _portfolioReliability(
          b,
        ).compareTo(_portfolioReliability(a));
        if (reliability != 0) return reliability;

        final fixture = a.match.fixtureId.compareTo(b.match.fixtureId);
        if (fixture != 0) return fixture;

        return a.market.compareTo(b.market);
      });

    final valueAvoid = <int>{
      ...coreAlternatives,
      ...probabilityAlternatives,
      ...balanceAlternatives,
    };

    final valueCoupon = _portfolioVariantTake(
      valueRanked,
      _count,
      seed: sharedCore,
      avoidFixtures: valueAvoid,
    );

    // ============================================================
    // 5. DIVERSIFICATA
    // ============================================================
    //
    // Misura quante volte ogni partita è già comparsa.
    // A parità di utilizzo vince sempre la candidata più affidabile.
    final usage = <int, int>{};

    void registerUsage(List<_CouponPick> coupon) {
      for (final item in coupon) {
        usage[item.match.fixtureId] = (usage[item.match.fixtureId] ?? 0) + 1;
      }
    }

    registerUsage(coreCoupon);
    registerUsage(probabilityCoupon);
    registerUsage(balanceCoupon);
    registerUsage(valueCoupon);

    final diversifiedRanked = List<_CouponPick>.of(eligible)
      ..sort((a, b) {
        final usageA = usage[a.match.fixtureId] ?? 0;
        final usageB = usage[b.match.fixtureId] ?? 0;

        final use = usageA.compareTo(usageB);
        if (use != 0) return use;

        final reliability = _portfolioReliability(
          b,
        ).compareTo(_portfolioReliability(a));
        if (reliability != 0) return reliability;

        final probability = b.probability.compareTo(a.probability);
        if (probability != 0) return probability;

        return b.rankScore.compareTo(a.rankScore);
      });

    final diversifiedCoupon = _portfolioVariantTake(
      diversifiedRanked,
      _count,
      seed: sharedCore,
    );

    debugPrint(
      'PORTFOLIO ELIGIBLE: '
      '${eligible.length}/${source.length} '
      '(nessun filtro EV/edge)',
    );

    // P4.1 — UNIQUE SYSTEM
    //
    // Il sistema non deve mostrare due schedine identiche solo
    // per raggiungere artificialmente il numero massimo di varianti.
    //
    // La chiave viene costruita su fixture + mercato e ordinata:
    // la stessa combinazione resta quindi identica anche se i pick
    // arrivano in un ordine differente.
    final rawPortfolio = <_PortfolioShadow>[
      _PortfolioShadow(name: 'CORE', picks: coreCoupon),
      _PortfolioShadow(name: 'PROBABILITÀ', picks: probabilityCoupon),
      _PortfolioShadow(name: 'EQUILIBRIO', picks: balanceCoupon),
      _PortfolioShadow(name: 'VALUE', picks: valueCoupon),
      _PortfolioShadow(name: 'DIVERSIFICATA', picks: diversifiedCoupon),
    ];

    String combinationKey(_PortfolioShadow coupon) {
      final keys =
          coupon.picks
              .map((item) => '${item.match.fixtureId}|${item.market}')
              .toList()
            ..sort();

      return keys.join('||');
    }

    final seenCombinations = <String>{};
    final uniquePortfolio = <_PortfolioShadow>[];

    for (final coupon in rawPortfolio) {
      final key = combinationKey(coupon);

      if (seenCombinations.add(key)) {
        uniquePortfolio.add(coupon);
      } else {
        debugPrint('SISTEMA DUPLICATO ESCLUSO: ${coupon.name}');
      }
    }

    debugPrint(
      'SISTEMA UNICO: '
      '${uniquePortfolio.length}/${rawPortfolio.length} '
      'combinazioni distinte',
    );

    return uniquePortfolio;
  }

  void _logPortfolioShadow(List<_PortfolioShadow> portfolios) {
    if (portfolios.isEmpty) return;

    String pickKey(_CouponPick item) =>
        '${item.match.fixtureId}|${item.market.trim().toUpperCase()}';

    debugPrint('');
    debugPrint('========================================');
    debugPrint('GOALVDLINE PORTFOLIO ENGINE — P3A SHADOW');
    debugPrint('========================================');

    final union = <String>{};

    for (final portfolio in portfolios) {
      final keys = portfolio.picks.map(pickKey).toSet();
      union.addAll(keys);

      debugPrint('');
      debugPrint(
        '${portfolio.name} '
        '| ${portfolio.picks.length}/$_count eventi',
      );

      for (var index = 0; index < portfolio.picks.length; index++) {
        final item = portfolio.picks[index];

        debugPrint(
          '${index + 1}. '
          '${item.match.homeTeam} - ${item.match.awayTeam} '
          '| ${item.market} '
          '| P ${item.probability} '
          '| REL ${_portfolioReliability(item)} '
          '| EV ${item.expectedValue.toStringAsFixed(3)} '
          '| EDGE ${item.edge.toStringAsFixed(3)}',
        );
      }
    }

    debugPrint('');
    debugPrint('--- OVERLAP ---');

    for (var i = 0; i < portfolios.length; i++) {
      final a = portfolios[i];
      final aKeys = a.picks.map(pickKey).toSet();

      for (var j = i + 1; j < portfolios.length; j++) {
        final b = portfolios[j];
        final bKeys = b.picks.map(pickKey).toSet();

        final overlap = aKeys.intersection(bKeys).length;
        final denominator = math.min(aKeys.length, bKeys.length);

        debugPrint(
          '${a.name} ↔ ${b.name}: '
          '$overlap/$denominator',
        );
      }
    }

    final uniqueFixtures = portfolios
        .expand((portfolio) => portfolio.picks)
        .map((item) => item.match.fixtureId)
        .toSet();

    debugPrint('');
    debugPrint(
      'Selezioni uniche: ${union.length} | '
      'Partite uniche per Diego: ${uniqueFixtures.length}',
    );
    debugPrint('========================================');
  }

  void _logReliabilityRankingShadow(List<_CouponPick> source) {
    if (source.isEmpty) return;

    final currentRanking = List<_CouponPick>.of(source);

    currentRanking.sort((a, b) {
      final score = b.rankScore.compareTo(a.rankScore);
      if (score != 0) return score;

      final probability = b.probability.compareTo(a.probability);
      if (probability != 0) return probability;

      return b.analysis.smartScore.compareTo(a.analysis.smartScore);
    });

    final reliabilityRanking = List<_CouponPick>.of(source);

    reliabilityRanking.sort(_reliabilityRankingCompare);

    // Simuliamo anche l'Auditor su ENTRAMBI i ranking.
    //
    // È solo diagnostica: non modifica qualified, feasible
    // né la schedina realmente generata.
    List<_CouponPick> auditedTop(List<_CouponPick> ranking) {
      final top = <_CouponPick>[];

      for (final item in ranking) {
        final audit = SmartBetLocalAuditor.evaluate(
          analysis: item.analysis,
          market: item.market,
          probability: item.probability,
          odd: item.odd ?? 0.0,
        );

        if (audit.isBlocked || audit.blocksMarket(item.market)) {
          continue;
        }

        top.add(item);

        if (top.length >= _count) {
          break;
        }
      }

      return top;
    }

    final currentTop = auditedTop(currentRanking);
    final reliabilityTop = auditedTop(reliabilityRanking);

    String keyOf(_CouponPick item) =>
        '${item.match.fixtureId}|${item.market.trim().toUpperCase()}';

    final currentIds = currentTop.map(keyOf).toSet();
    final reliabilityIds = reliabilityTop.map(keyOf).toSet();

    final overlap = currentIds.intersection(reliabilityIds).length;

    debugPrint('');
    debugPrint('========================================');
    debugPrint('SMARTBET RELIABILITY RANKING SHADOW');
    debugPrint('========================================');
    debugPrint(
      'Overlap POST-AUDITOR: $overlap/${currentTop.length} '
      '| candidate: ${source.length}',
    );

    debugPrint('');
    debugPrint('--- TOP ATTUALE ---');

    for (var index = 0; index < currentTop.length; index++) {
      final item = currentTop[index];

      debugPrint(
        '${index + 1}. ${item.match.homeTeam} - ${item.match.awayTeam} '
        '| ${item.market} '
        '| P ${item.probability} '
        '| REL ${item.reliabilityScore ?? -1} '
        '| OLD ${item.rankScore.toStringAsFixed(1)}',
      );
    }

    debugPrint('');
    debugPrint('--- TOP RELIABILITY ---');

    for (var index = 0; index < reliabilityTop.length; index++) {
      final item = reliabilityTop[index];

      debugPrint(
        '${index + 1}. ${item.match.homeTeam} - ${item.match.awayTeam} '
        '| ${item.market} '
        '| P ${item.probability} '
        '| REL ${item.reliabilityScore ?? -1} '
        '| OLD ${item.rankScore.toStringAsFixed(1)}',
      );
    }

    final entering = reliabilityTop
        .where((item) => !currentIds.contains(keyOf(item)))
        .toList();

    final leaving = currentTop
        .where((item) => !reliabilityIds.contains(keyOf(item)))
        .toList();

    debugPrint('');
    debugPrint('--- DIFFERENZE ---');

    if (entering.isEmpty && leaving.isEmpty) {
      debugPrint('Nessun cambio nelle partite selezionate.');
    } else {
      for (final item in entering) {
        debugPrint(
          'ENTRA: ${item.match.homeTeam} - ${item.match.awayTeam} '
          '| ${item.market} '
          '| P ${item.probability} '
          '| REL ${item.reliabilityScore ?? -1}',
        );
      }

      for (final item in leaving) {
        debugPrint(
          'ESCE: ${item.match.homeTeam} - ${item.match.awayTeam} '
          '| ${item.market} '
          '| P ${item.probability} '
          '| REL ${item.reliabilityScore ?? -1}',
        );
      }
    }

    debugPrint('========================================');
  }

  void _logReliabilityShadow(List<_CouponPick> selected) {
    if (selected.isEmpty) return;

    debugPrint('');
    debugPrint('========================================');
    debugPrint('SMARTBET RELIABILITY SHADOW');
    debugPrint('========================================');

    for (final item in selected) {
      debugPrint('');
      debugPrint(
        '${item.match.homeTeam} - ${item.match.awayTeam} '
        '| DATA ${item.analysis.dataConfidence} '
        '| PRED ${item.analysis.predictionConfidence}',
      );

      final candidates = _sportsMarketCandidates(item.analysis);

      for (final candidate in candidates.take(6)) {
        final reliability = SmartBetReliabilityService.score(
          analysis: item.analysis,
          market: candidate.market,
          probability: candidate.probability,
        );

        final marker = candidate.market == item.market ? ' ★ SELEZIONATO' : '';

        debugPrint(
          '${candidate.market.padRight(22)} '
          'P ${candidate.probability.toString().padLeft(3)} '
          'REL ${(reliability?.toString() ?? 'N/D').padLeft(3)}'
          '$marker',
        );
      }
    }

    debugPrint('');
    debugPrint('========================================');
  }

  List<_CouponPick> _liveSelectionSnapshot(List<_CouponPick> source) {
    final ranked = List<_CouponPick>.of(source);

    ranked.sort((a, b) {
      final score = b.rankScore.compareTo(a.rankScore);
      if (score != 0) return score;

      final probability = b.probability.compareTo(a.probability);
      if (probability != 0) return probability;

      return b.analysis.smartScore.compareTo(a.analysis.smartScore);
    });

    final selected = ranked.take(_count).toList();
    selected.sort(_presentationCompare);
    return selected;
  }

  // ============================================================
  // RIEPILOGO
  // ============================================================

  double get _averageProbability {
    if (_results.isEmpty) return 0;

    return _results.map((e) => e.probability).reduce((a, b) => a + b) /
        _results.length;
  }

  double get _averageSmartScore {
    if (_results.isEmpty) return 0;

    return _results.map((e) => e.analysis.smartScore).reduce((a, b) => a + b) /
        _results.length;
  }

  double get _combinedProbability {
    if (_results.isEmpty) return 0;

    var value = 1.0;

    for (final item in _results) {
      value *= item.probability / 100.0;
    }

    return value;
  }

  double? get _totalOdd {
    if (_results.isEmpty) return null;

    var value = 1.0;

    for (final item in _results) {
      final odd = item.odd;

      if (odd == null) {
        return null;
      }

      value *= odd;
    }

    return value;
  }

  String get _riskLabel {
    final combined = _combinedProbability;
    final totalOdd = _totalOdd ?? 0;

    if (_results.length >= 10 || totalOdd >= 20.0 || combined < 0.05) {
      return 'Alto';
    }

    if (_results.length >= 7 || totalOdd >= 10.0 || combined < 0.15) {
      return 'Medio-Alto';
    }

    if (_results.length >= 5 || totalOdd >= 5.0 || combined < 0.65) {
      return 'Medio';
    }

    return 'Contenuto';
  }

  String get _activeCouponName {
    if (_mode == _CouponMode.manual) {
      return 'MANUALE';
    }

    if (_portfolioResults.isEmpty) {
      return 'GOALVDLINE';
    }

    final safeIndex = _selectedPortfolioIndex.clamp(
      0,
      _portfolioResults.length - 1,
    );

    return _portfolioResults[safeIndex].name;
  }

  // ============================================================
  // CONDIVIDI
  // ============================================================

  // Modalità aggiuntiva, separata dal sistema/portfolio già esistente.
  // Le tre schedine mantengono gli stessi fixtureId.
  Future<void> _createSameMatchesSystem() async {
    if (_mode != _CouponMode.automatic ||
        _loading ||
        _threeSystemLoading ||
        _results.length < 3 ||
        _results.length > 15) {
      return;
    }

    final originalPicks = List<_CouponPick>.of(_results);
    setState(() => _threeSystemLoading = true);
    final alternatives = <int, List<GoalVdLineSystemSelection>>{};

    try {
      // Manteniamo i dati originali del motore. Solo mercati con
      // probabilità sufficiente e quota reale diventano alternative.
      for (final base in originalPicks) {
        // Gli handicap ampi meritano alternative anche quando il modello
        // assegna loro una probabilità elevata.
        if (base.probability >= 80 &&
            !SmartBetHighHandicapAlternativeService.needsAlternative(
                base.market)) {
          continue;
        }
        final odds = await _oddsService.getFixtureMarketOdds(
          fixtureId: base.match.fixtureId,
          italianBookmakerOnly: _italyScheduleOnly,
        );
        final candidates = _sportsMarketCandidates(base.analysis);
        final allowed = <GoalVdLineSystemSelection>[];
        for (final candidate in candidates) {
          if (candidate.market == base.market) continue;
          final probability = _livePercent(
            candidate.market,
            candidate.probability,
            base.match.fixtureId,
          );
          if (!GoalVdLineCouponProbabilityPolicy.accepts(
            probability: probability,
            minimumPercent: math.max(65, _minimumCouponProbability),
          )) {
            continue;
          }
          final quote = odds?.oddFor(candidate.market);
          if (quote == null || !quote.odd.isFinite || quote.odd <= _minimumOdd) {
            continue;
          }
          final audit = SmartBetLocalAuditor.evaluate(
            analysis: base.analysis,
            market: candidate.market,
            probability: probability,
            odd: quote.odd,
          );
          if (audit.isBlocked || audit.blocksMarket(candidate.market)) {
            continue;
          }
          allowed.add(
            GoalVdLineSystemSelection(
              fixtureId: base.match.fixtureId,
              market: candidate.market,
              probability: probability,
              odd: quote.odd,
              bookmaker: quote.bookmakerName,
            ),
          );
        }
        alternatives[base.match.fixtureId] = allowed;
      }

      final original = originalPicks
          .map(
            (item) => GoalVdLineSystemSelection(
              fixtureId: item.match.fixtureId,
              market: item.market,
              probability: item.probability,
              odd: item.odd ?? double.nan,
              bookmaker: item.bookmaker,
            ),
          )
          .toList();

      final coupons = GoalVdLineThreeCouponSystem.create(
        original: original,
        alternatives: alternatives,
        minimumProbability: math.max(65, _minimumCouponProbability),
      );
      if (!mounted) return;
      if (coupons == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Non ci sono tre combinazioni diverse con mercati '
              'sufficientemente affidabili per queste stesse partite.',
            ),
          ),
        );
        return;
      }
      final matchesById = <int, MatchModel>{
        for (final item in originalPicks) item.match.fixtureId: item.match,
      };
      if (coupons.length < 3 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(
            'Disponibili ${coupons.length} schedine valide su 3: '
            'nessun mercato o quota è stato inventato.',
          )),
        );
      }
      await _showThreeSystemCoupons(coupons, matchesById);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Non è stato possibile recuperare le quote '
              'alternative. Riprova più tardi.',
            ),
          ),
        );
      }
      debugPrint('GoalVdLine three-coupon system: $error');
    } finally {
      if (mounted) setState(() => _threeSystemLoading = false);
    }
  }

  Future<void> _showThreeSystemCoupons(
    List<List<GoalVdLineSystemSelection>> coupons,
    Map<int, MatchModel> matchesById,
  ) async {
    const names = ['ORIGINALE', 'ALTERNATIVA 1', 'ALTERNATIVA 2'];
    String summary() {
      final buffer = StringBuffer('GOALVDLINE — ${coupons.length} SCHEDINE, STESSE PARTITE\n');
      for (var index = 0; index < coupons.length; index++) {
        final coupon = coupons[index];
        final total = coupon.fold<double>(
          1.0,
          (value, pick) => value * pick.odd,
        );
        buffer.writeln('\n${names[index]} | '
            '${coupon.length} partite | Quota ${total.toStringAsFixed(2)}');
        for (final pick in coupon) {
          final match = matchesById[pick.fixtureId];
          final matchName = match == null
              ? 'Partita ${pick.fixtureId}'
              : '${match.homeTeam} - ${match.awayTeam}';
          buffer.writeln(
            '$matchName | ${GoalVdLineMarketRelationService.displayMarket(pick.market)} '
            '| ${pick.probability}% | ${pick.odd.toStringAsFixed(2)}'
            ' | ${pick.bookmaker}',
          );
        }
      }
      return buffer.toString();
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111827),
      builder: (sheetContext) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.92,
          child: GoalVdLineThreeCouponViewer(
            coupons: coupons,
            matchesById: matchesById,
            onShareAll: () => Share.share(summary()),
          ),
        ),
      ),
    );
  }

  Future<void> _share() async {
    if (_results.isEmpty) return;

    final text = StringBuffer()
      ..writeln('GOALVDLINE — SCHEDINA $_activeCouponName')
      ..writeln()
      ..writeln('${_results.length} partite')
      ..writeln(
        _totalOdd == null
            ? 'Quota totale: non disponibile (Combo Chance senza quota reale)'
            : 'Quota totale: ${_totalOdd!.toStringAsFixed(2)}',
      )
      ..writeln('Probabilità media: ${_averageProbability.toStringAsFixed(1)}%')
      ..writeln('Smart Score medio: ${_averageSmartScore.toStringAsFixed(1)}')
      ..writeln(
        'Probabilità combinata teorica: '
        '${(_combinedProbability * 100).toStringAsFixed(2)}%',
      )
      ..writeln('Rischio: $_riskLabel')
      ..writeln();

    for (var i = 0; i < _results.length; i++) {
      final item = _results[i];
      final displayMarket = GoalVdLineMarketRelationService.displayMarket(
        item.market,
      );

      text
        ..writeln('${i + 1}. ${item.match.homeTeam} - ${item.match.awayTeam}')
        ..writeln(
          item.odd == null
              ? '   $displayMarket — ${item.probability}% '
                    '(quota combo non disponibile)'
              : '   $displayMarket @ ${item.odd!.toStringAsFixed(2)} '
                    '— ${item.probability}%',
        );

      if (item.bookmaker.trim().isNotEmpty) {
        text.writeln('   ${item.bookmaker}');
      }
    }

    text
      ..writeln()
      ..writeln(
        'Analisi statistica a scopo informativo. Gioca responsabilmente.',
      );

    await SharePlus.instance.share(
      ShareParams(
        text: text.toString(),
        subject: 'GoalVdLine — Schedina $_activeCouponName',
      ),
    );
  }

  // ============================================================
  // UI
  // ============================================================

  Color _probabilityColor(int value) {
    if (value >= 75) return Colors.greenAccent;
    if (value >= 65) return Colors.orangeAccent;
    return Colors.white70;
  }

  Widget _riskProfileSelector() {
    Widget chip(_CouponRisk risk, String label, String shortDescription) {
      final selected = _risk == risk;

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
            : (enabled) {
                if (!enabled) return;

                setState(() {
                  _risk = risk;
                  _results.clear();
                  _portfolioResults.clear();
                  _selectedPortfolioIndex = 0;
                  _error = null;
                  _notice = null;
                });
              },
      );
    }

    String description;

    switch (_risk) {
      case _CouponRisk.prudent:
        description =
            'Più CORE condivise e meno rotazione: privilegia '
            'continuità e affidabilità tra le schedine.';
        break;
      case _CouponRisk.balanced:
        description = 'Equilibrio tra CORE condivise, alternative e value.';
        break;
      case _CouponRisk.aggressive:
        description =
            'Meno CORE fisse e maggiore rotazione tra alternative '
            'valide e value. Non abbassa i criteri di qualità.';
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Profilo del sistema',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_CouponRisk.prudent, 'PRUDENTE', 'Più CORE'),
            chip(_CouponRisk.balanced, 'EQUILIBRATO', 'Bilanciato'),
            chip(_CouponRisk.aggressive, 'AGGRESSIVO', 'Più rotazione'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _minimumProbabilitySelector() {
    Widget choice(String label, int minimum) {
      final selected = _minimumCouponProbability == minimum;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: _loading
            ? null
            : (_) => setState(() {
                _minimumCouponProbability = minimum;
                _results.clear();
                _portfolioResults.clear();
                _selectedPortfolioIndex = 0;
                _error = null;
                _notice = null;
              }),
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
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Probabilità minima del mercato',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            choice('Standard', 0),
            choice('≥65%', 65),
            choice('≥75%', 75),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Il filtro usa la probabilità del mercato, anche dopo la '
          'calibrazione adattiva. Standard mantiene il recupero al 55%. '
          'Se gli eventi idonei non bastano, non vengono aggiunti pronostici '
          'sotto la soglia scelta.',
          style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
        ),
      ],
    );
  }

  Widget _portfolioSelector() {
    if (_mode != _CouponMode.automatic ||
        _portfolioResults.length <= 1 ||
        _loading) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SISTEMA GOALVDLINE',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(_portfolioResults.length, (index) {
              final portfolio = _portfolioResults[index];
              final selected = index == _selectedPortfolioIndex;

              return Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(
                  label: Text(portfolio.name),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: const Color(0xFF00C853),
                  backgroundColor: const Color(0xFF1F2937),
                  side: BorderSide(
                    color: selected ? const Color(0xFF00C853) : Colors.white12,
                  ),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (enabled) {
                    if (!enabled) return;

                    setState(() {
                      _selectedPortfolioIndex = index;

                      _results
                        ..clear()
                        ..addAll(portfolio.picks);
                    });
                  },
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _modeSelector() {
    Widget chip(_CouponMode mode, String label, IconData icon) {
      final selected = _mode == mode;

      return ChoiceChip(
        avatar: Icon(
          icon,
          size: 17,
          color: selected ? Colors.white : Colors.white54,
        ),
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
                  _mode = mode;
                  _results.clear();
                  _portfolioResults.clear();
                  _selectedPortfolioIndex = 0;
                  _error = null;
                  _notice = null;
                });
              },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Modalità',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            chip(_CouponMode.automatic, 'AUTOMATICA', Icons.auto_awesome),
            chip(_CouponMode.manual, 'MANUALE', Icons.touch_app_outlined),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          _mode == _CouponMode.automatic
              ? 'GoalVdLine sceglie autonomamente le partite migliori.'
              : 'Scegli tu fino a 15 partite ufficiali. '
                    'SmartBet e DiegoAI le analizzano senza sostituirle.',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  String _manualMatchDate(MatchModel match) {
    final date = DateTime.tryParse(match.date)?.toLocal();

    if (date == null) {
      return match.league;
    }

    final day = date.day.toString().padLeft(2, '0');

    final month = date.month.toString().padLeft(2, '0');

    final hour = date.hour.toString().padLeft(2, '0');

    final minute = date.minute.toString().padLeft(2, '0');

    return '$day/$month • $hour:$minute • ${match.league}';
  }

  List<MatchModel> _manualSelectedList() {
    final matches = _manualSelectedMatches.values.toList();

    matches.sort((a, b) {
      final dateA = DateTime.tryParse(a.date);
      final dateB = DateTime.tryParse(b.date);

      if (dateA != null && dateB != null) {
        return dateA.compareTo(dateB);
      }

      return a.homeTeam.compareTo(b.homeTeam);
    });

    return matches;
  }

  Future<List<MatchModel>> _manualAvailableMatches() async {
    final all = await _loadMatchesForSelectedPeriod();

    final matches = _applyCompetitionFilter(
        all.where((match) => match.fixtureId > 0 &&
            match.hasTeamIds && _isUpcoming(match)).toList());

    matches.sort((a, b) {
      final dateA = DateTime.tryParse(a.date);
      final dateB = DateTime.tryParse(b.date);

      if (dateA != null && dateB != null) {
        return dateA.compareTo(dateB);
      }

      return a.homeTeam.compareTo(b.homeTeam);
    });

    return matches;
  }

  Future<void> _openManualMatchSelector() async {
    if (_loading) return;

    List<MatchModel> matches;

    try {
      matches = await _manualAvailableMatches();
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossibile caricare le partite disponibili.'),
        ),
      );
      return;
    }

    if (!mounted) return;

    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nessuna partita disponibile con i filtri attuali.'),
        ),
      );
      return;
    }

    var query = '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF111827),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalContext, setSheetState) {
            final normalized = query.trim().toLowerCase();

            final filtered = normalized.isEmpty
                ? matches
                : matches.where((match) {
                    final source =
                        '${match.homeTeam} '
                                '${match.awayTeam} '
                                '${match.league} '
                                '${match.country}'
                            .toLowerCase();

                    return source.contains(normalized);
                  }).toList();

            // Display-only ordering matching other GoalVdLine lists.
            final ordered = List<MatchModel>.of(filtered)
              ..sort((a, b) {
                final areaA = GoalVdLineCompetitionOrder.displayCountry(
                    a.country, a.league);
                final areaB = GoalVdLineCompetitionOrder.displayCountry(
                    b.country, b.league);
                final byCountry = GoalVdLineCompetitionOrder.compareCountries(
                    areaA, areaB);
                if (byCountry != 0) return byCountry;
                final byLeague = GoalVdLineCompetitionOrder.compareLeagues(
                    a.league, b.league);
                if (byLeague != 0) return byLeague;
                return GoalVdLineCompetitionOrder.compareTimes(a.date, b.date);
              });

            return SizedBox(
              height: MediaQuery.of(modalContext).size.height * 0.84,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Seleziona partite',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '${_manualSelectedMatches.length}/15',
                          style: const TextStyle(
                            color: Color(0xFF00C853),
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: TextField(
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Cerca squadra o campionato',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Colors.white54,
                        ),
                        filled: true,
                        fillColor: const Color(0xFF1F2937),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (value) {
                        setSheetState(() {
                          query = value;
                        });
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${ordered.length} partite in elenco • '
                        '${_manualSelectedMatches.length}/15 selezionate',
                        style: const TextStyle(
                          color: Colors.white54, fontSize: 11),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ordered.isEmpty
                        ? const Center(
                            child: Text(
                              'Nessuna partita trovata',
                              style: TextStyle(color: Colors.white54),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            itemCount: ordered.length,
                            separatorBuilder: (_, _) =>
                                const Divider(color: Colors.white10, height: 1),
                            itemBuilder: (context, index) {
                              final match = ordered[index];
                              final area = GoalVdLineCompetitionOrder.displayCountry(
                                  match.country, match.league);
                              final previous = index > 0 ? ordered[index - 1] : null;
                              final previousArea = previous == null
                                  ? null
                                  : GoalVdLineCompetitionOrder.displayCountry(
                                      previous.country, previous.league);
                              final newArea = area != previousArea;
                              final newLeague =
                                  newArea || previous?.league != match.league;
                              final selected = _manualSelectedMatches
                                  .containsKey(match.fixtureId);

                              return Column(
                                key: ValueKey('manual-fixture-${match.fixtureId}'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (newArea)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(10, 15, 10, 6),
                                      child: Text(
                                        '${GoalVdLineCompetitionOrder.flag(area)} $area',
                                        style: const TextStyle(
                                          color: Color(0xFF00C853),
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  if (newLeague)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(12, 4, 10, 5),
                                      child: Text(
                                        GoalVdLineCompetitionOrder.league(match.league),
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  CheckboxListTile(
                                value: selected,
                                activeColor: const Color(0xFF00C853),
                                checkColor: Colors.white,
                                title: Text(
                                  '${match.homeTeam} - ${match.awayTeam}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${match.country} • '
                                  '${_manualMatchDate(match)}',
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                                onChanged: (_) {
                                  if (selected) {
                                    setState(() {
                                      _manualSelectedMatches.remove(
                                        match.fixtureId,
                                      );
                                      _results.clear();
                                      _portfolioResults.clear();
                                      _selectedPortfolioIndex = 0;
                                      _error = null;
                                      _notice = null;
                                    });

                                    setSheetState(() {});
                                    return;
                                  }

                                  if (_manualSelectedMatches.length >= 15) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Puoi selezionare al massimo 15 partite.',
                                        ),
                                      ),
                                    );
                                    return;
                                  }

                                  setState(() {
                                    _manualSelectedMatches[match.fixtureId] =
                                        match;

                                    _results.clear();
                                    _portfolioResults.clear();
                                    _selectedPortfolioIndex = 0;
                                    _error = null;
                                    _notice = null;
                                  });

                                  setSheetState(() {});
                                },
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF00C853),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('FATTO'),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _manualSelectionPanel() {
    final matches = _manualSelectedList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Partite scelte',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${matches.length}/15',
                style: const TextStyle(
                  color: Color(0xFF00C853),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'GoalVdLine analizzerà esattamente '
            'le partite che scegli.',
            style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.35),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _loading ? null : _openManualMatchSelector,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('SELEZIONA PARTITE'),
            ),
          ),
          if (matches.isNotEmpty) ...[
            const Divider(color: Colors.white12, height: 18),
            ...matches.map(
              (match) => Column(
                key: ValueKey('manual-selected-${match.fixtureId}'),
                children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    leading: const Icon(Icons.check_circle_outline,
                        color: Color(0xFF00C853), size: 21),
                    title: Text(
                      '${match.homeTeam} - ${match.awayTeam}',
                      style: const TextStyle(
                        color: Colors.white, fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      _manualMatchDate(match),
                      style: const TextStyle(
                        color: Colors.white54, fontSize: 11,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Rimuovi partita',
                      onPressed: _loading
                          ? null
                          : () {
                              setState(() {
                                _manualSelectedMatches.remove(match.fixtureId);
                                _results.clear();
                                _portfolioResults.clear();
                                _selectedPortfolioIndex = 0;
                                _error = null;
                                _notice = null;
                              });
                            },
                      icon: const Icon(
                        Icons.close, color: Colors.redAccent, size: 20,
                      ),
                    ),
                  ),
                  const Divider(color: Colors.white10, height: 1),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _periodSelector() {
    Widget chip(_CouponPeriod period, String label) {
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
                if (period == _CouponPeriod.custom) {
                  await _selectCustomPeriod();
                  return;
                }

                setState(() {
                  _period = period;
                  _selectedCompetitionKeys.clear();
                  _manualSelectedMatches.clear();
                  _results.clear();
                  _portfolioResults.clear();
                  _selectedPortfolioIndex = 0;
                  _error = null;
                  _notice = null;
                });
              },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Periodo partite',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_CouponPeriod.today, 'OGGI'),
            chip(_CouponPeriod.weekend, 'FINE SETTIMANA'),
            chip(_CouponPeriod.next3Days, '3 GIORNI'),
            chip(_CouponPeriod.custom, 'PERSONALIZZATO'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Periodo selezionato: $_periodLabel',
          style: const TextStyle(
            color: Color(0xFF00C853),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Future<void> _openCompetitionFilter() async {
    try {
      // Catalogo stagionale + calendario senza alcun filtro bookmaker.
      // Il catalogo non obbliga l'utente a scegliere una competizione.
      final catalogFuture = _competitionCatalog.load()
          .catchError((Object error) {
            debugPrint('CATALOGO COMPETIZIONI: $error');
            return <FootballCompetitionCatalogEntry>[];
          });
      final all = await _loadMatchesForSelectedPeriod();
      final available = all.where((m) =>
          m.fixtureId > 0 && m.hasTeamIds && _isUpcoming(m)).toList();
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
        _catalogByKey = {for (final entry in catalog) entry.selectionKey: entry};
        _selectedCompetitionKeys
          ..clear()
          ..addAll(selected);

        _manualSelectedMatches.clear();
        _results.clear();
        _portfolioResults.clear();
        _selectedPortfolioIndex = 0;
        _error = null;
        _notice = null;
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

  Widget _competitionSelector() {
    final all = _selectedCompetitionKeys.isEmpty;

    final leagues =
        _selectedCompetitionKeys
            .map((key) {
              final parts = key.split('|||');
              return parts.length > 1
                  ? parts.last.trim()
                  : (_catalogByKey[key]?.name ?? key.trim());
            })
            .where((name) => name.isNotEmpty)
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final summary = all
        ? 'Tutti i campionati, inclusi quelli non ancora quotati in Italia.'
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

  Widget _progress() {
    if (!_loading) return const SizedBox.shrink();

    final advancedPhase =
        _phase == 'advanced' ||
        _phase == 'audit' ||
        _phase == 'odds' ||
        _phase == 'selection' ||
        _phase == 'recovery' ||
        _phase == 'diego' ||
        _phase == 'history';
    final current = advancedPhase ? _oddsProcessed : _processed;
    final total = advancedPhase ? _oddsTotal : _total;
    final indeterminate =
        _phase == 'portfolio' ||
        _phase == 'diegoFallback' ||
        (_phase == 'audit' && total > 0 && current >= total);
    final value = !indeterminate && total > 0
        ? (current / total).clamp(0.0, 1.0).toDouble()
        : null;

    String title;
    String subtitle;

    if (_phase == 'manual') {
      title = 'Analisi manuale: $current / $total';
      subtitle =
          'SmartBet + DiegoAI stanno analizzando '
          'soltanto le partite che hai selezionato.';
    } else if (_phase == 'advanced') {
      title = 'Analisi GoalVdLine: $current / $total';
      final remaining = math.max(0, total - current);
      subtitle = current == 0
          ? 'Avvio analisi avanzata delle candidate migliori…'
          : remaining > 0
          ? '$current candidate completate • $remaining ancora in analisi.'
          : 'Analisi GoalVdLine completata. Passaggio alle quote…';
    } else if (_phase == 'audit') {
      title = 'Controllo fattibilità: $current / $total';
      final remaining = math.max(0, total - current);
      subtitle = current == 0
          ? 'L’Auditor verifica solo le selezioni finali di GoalVdLine…'
          : remaining > 0
          ? '$current controllate • $remaining ancora da verificare.'
          : 'Controlli eseguiti. Preparazione della fase successiva…';
    } else if (_phase == 'odds') {
      title =
          'Quote + selezione: $current / $total • ${_results.length} / $_count trovate';
      subtitle =
          'Le selezioni valide compaiono subito qui sotto mentre GoalVdLine continua.';
    } else if (_phase == 'selection') {
      title = 'Selezione mercati: $current / $total';
      subtitle = 'Verifica delle candidate con le quote disponibili.';
    } else if (_phase == 'portfolio') {
      title = 'Costruzione del sistema';
      subtitle = 'Preparazione delle schedine coordinate dal pool verificato.';
    } else if (_phase == 'diego') {
      title = 'Analisi Diego AI: $current / $total';
      subtitle = 'Confronto sulle partite uniche del sistema.';
    } else if (_phase == 'diegoFallback') {
      title = 'Completamento analisi sportive';
      subtitle = 'Confronto con Diego AI sui risultati disponibili.';
    } else if (_phase == 'history') {
      title = 'Registrazione analisi: $current / $total';
      subtitle = 'Aggiornamento dello storico prima dei risultati.';
    } else if (_phase == 'recovery') {
      title =
          'Ricerca alternative: $current / $total • ${_results.length} / $_count trovate';
      subtitle =
          'GoalVdLine prova altre candidate senza abbassare quota minima o criteri di qualità.';
    } else {
      title = 'Scansione statistica: $current / $total';
      subtitle =
          'SmartCore sta confrontando le partite disponibili prima dell’analisi AI.';
    }

    return Column(
      children: [
        const SizedBox(height: 18),
        LinearProgressIndicator(
          value: value,
          minHeight: 7,
          borderRadius: BorderRadius.circular(20),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white54, fontSize: 11),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white30, fontSize: 9),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: const Text('Crea Schedina GoalVdLine'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00C853), Color(0xFF00A896)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome_motion, color: Colors.white, size: 30),
                SizedBox(height: 10),
                Text(
                  'LA MIA SCHEDINA GOALVDLINE',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'GoalVdLine analizza il pool disponibile, seleziona le '
                  'giocate migliori e usa le quote reali solo nella fase finale.',
                  style: TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _modeSelector(),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.psychology_outlined,
              color: Color(0xFF00C853),
            ),
            title: const Text(
              'Apprendimento locale (sperimentale)',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(
              _liveLearningStatus ??
                  (!_deviceLearningReady
                      ? 'Verifica preferenza locale in corso...'
                      : _liveLearningOptIn
                      ? 'Abilitato sul dispositivo. Le correzioni sono '
                            'soggette ai controlli statistici. '
                            'Puoi cambiarlo nelle Impostazioni.'
                      : 'Disabilitato. Puoi attivarlo nelle Impostazioni.'),
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ),

          const SizedBox(height: 22),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ANALISI GOALVDLINE COMPLETA',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Un’unica analisi approfondita costruisce il pool migliore. '
                  'Da questo pool GoalVdLine creerà un sistema di schedine coordinate senza '
                  'forzare eventi deboli.',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          _periodSelector(),

          const SizedBox(height: 14),

          _competitionSelector(),

          const SizedBox(height: 18),

          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1F2937),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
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
                    ? 'Filtra competizioni e quote verso marchi presenti in Italia. '
                      'Il feed non dimostra che la quota sia sul sito .it; '
                      'controlla prima di giocare.'
                    : 'Calendario completo: partite e quote reali anche da bookmaker esteri. '
                      'Verifica sempre che il mercato sia disponibile prima di giocare.',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
              onChanged: _loading
                  ? null
                  : (value) {
                      setState(() {
                        _italyScheduleOnly = value;
                        _manualSelectedMatches.clear();
                        _results.clear();
                        _portfolioResults.clear();
                        _selectedPortfolioIndex = 0;
                        _error = null;
                        _notice = null;
                      });
                    },
            ),
          ),

          const SizedBox(height: 22),

          if (_mode == _CouponMode.automatic) ...[
            _riskProfileSelector(),
            const SizedBox(height: 22),
            _minimumProbabilitySelector(),
            const SizedBox(height: 22),
            const Text(
              'Quante partite?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$_count partite',
              style: const TextStyle(
                color: Color(0xFF00C853),
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Slider(
              value: _count.toDouble(),
              min: 3,
              max: 15,
              divisions: 12,
              label: '$_count',
              activeColor: const Color(0xFF00C853),
              inactiveColor: Colors.white12,
              onChanged: _loading
                  ? null
                  : (value) {
                      final newCount = value.round();

                      if (newCount == _count) return;

                      setState(() {
                        _count = newCount;
                        _results.clear();
                        _portfolioResults.clear();
                        _selectedPortfolioIndex = 0;
                        _error = null;
                        _notice = null;
                      });
                    },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('3', style: TextStyle(color: Colors.white54)),
                  Text('9', style: TextStyle(color: Colors.white38)),
                  Text('15', style: TextStyle(color: Colors.white54)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _loading ? null : _createCoupon,
              icon: const Icon(Icons.auto_awesome),
              label: Text(
                _loading ? 'ANALISI IN CORSO...' : 'CREA SISTEMA GOALVDLINE',
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: const Color(0xFF00C853),
              ),
            ),
          ] else ...[
            _manualSelectionPanel(),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _loading || _manualSelectedMatches.isEmpty
                    ? null
                    : _analyzeManualCoupon,
                icon: const Icon(Icons.analytics_outlined),
                label: Text(
                  _loading
                      ? 'ANALISI IN CORSO...'
                      : 'ANALIZZA '
                            '${_manualSelectedMatches.length} '
                            'PARTITE',
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: const Color(0xFF00C853),
                ),
              ),
            ),
          ],

          _progress(),
          if (_error != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.orangeAccent, height: 1.4),
              ),
            ),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.orangeAccent.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _notice!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ),
          ],
          // La schedina automatica non deve sembrare pronta durante
          // l'analisi, il recupero quote o l'Auditor.
          if (_results.isNotEmpty &&
              (_mode == _CouponMode.manual || !_loading)) ...[
            const SizedBox(height: 28),
            Text(
              _loading
                  ? 'Selezioni provvisorie • '
                        '${_results.length}/'
                        '${_mode == _CouponMode.manual ? _manualSelectedMatches.length : _count}'
                  : _mode == _CouponMode.manual
                  ? 'Analisi manuale'
                  : 'Schedina $_activeCouponName',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_loading) ...[
              const SizedBox(height: 6),
              const Text(
                'GoalVdLine sta ancora lavorando: le selezioni possono aggiornarsi fino al completamento.',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
            if (_mode == _CouponMode.automatic &&
                _italyScheduleOnly && !_loading) ...[
              const SizedBox(height: 6),
              const Text(
                'QUOTE DA FEED INTERNAZIONALE • Marchio presente in Italia; '
                'mercato sul sito .it da verificare prima di giocare.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 10),
              ),
            ],
            if (_mode == _CouponMode.automatic &&
                !_loading &&
                _results.length < _count) ...[
              const SizedBox(height: 8),
              Text(
                '${_results.length} selezioni con quota nel feed su $_count richieste. '
                'Le altre stime sportive sono elencate separatamente.',
                key: const Key('b51-coupon-partial-count'),
                style: const TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ],
            if (_mode == _CouponMode.automatic &&
                _portfolioResults.length > 1 &&
                !_loading) ...[
              const SizedBox(height: 12),
              _portfolioSelector(),
            ],
            const SizedBox(height: 12),
            _summary(),
            const SizedBox(height: 15),
            ..._groupedResultWidgets(),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: _loading ? null : _share,
              icon: const Icon(Icons.ios_share_outlined),
              label: const Text('CONDIVIDI SCHEDINA'),
            ),
            if (_mode == _CouponMode.automatic) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed:
                    _loading || _threeSystemLoading ||
                            _results.length < 3 || _results.length > 15
                        ? null
                    : _createSameMatchesSystem,
                icon: const Icon(Icons.account_tree_outlined),
                label: Text(
                  _threeSystemLoading
                      ? 'RICERCA MERCATI ALTERNATIVI...'
                      : 'CREA 3 SCHEDINE — STESSE PARTITE',
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Modalità aggiuntiva: da 3 a 15 partite con quota nel feed, '
                  'anche se ne erano state richieste di più. '
                  'Le tre varianti usano le stesse squadre e solo '
                  'alternative con quote presenti nel feed e controlli locali superati.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
            ],
          ],
          if (_mode == _CouponMode.automatic &&
              !_loading &&
              _couponFixtureCount > 0 &&
              _results.length < _count) ...[
            const SizedBox(height: 12),
            Text(
              'DIAGNOSTICA RICERCA • '
              'Partite: $_couponFixtureCount • '
              'Pre-analisi valide: $_couponPreliminaryCount • '
              'Analisi avanzate: $_couponDeepCount • '
              'Selezioni con quota idonea prima dei recuperi: '
              '$_couponQuotedCount • '
              'Blocchi Auditor: $_couponAuditRejected',
              key: const Key('b52-coupon-search-diagnostics'),
              style: const TextStyle(
                color: Colors.white54, fontSize: 11, height: 1.4,
              ),
            ),
            if (_couponQuoteDiagnostics.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                _couponOddsDiagnosticText,
                key: const Key('b68-coupon-quote-diagnostics'),
                style: const TextStyle(
                  color: Colors.orangeAccent, fontSize: 11, height: 1.4,
                ),
              ),
            ],
          ],
          if (_mode == _CouponMode.automatic &&
              !_loading &&
              _results.length < _count &&
              _sportsOnlyPreview.any((forecast) => !_results.any(
                    (pick) => pick.match.fixtureId == forecast.match.fixtureId,
                  ))) ...[
            const SizedBox(height: 18),
            const Text(
              'ALTRE STIME AI — NON CONFERMATE PER LA SCHEDINA',
              style: TextStyle(color: Colors.orangeAccent,
                  fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Queste stime sportive non sono state confermate come giocabili '
              'per la schedina attuale. Quote mancanti, sotto 1,20 '
              'o controlli non superati possono limitarne l’utilizzo. '
              'Non vengono inventate quote.',
              style: TextStyle(color: Colors.white60, fontSize: 11),
            ),
            const SizedBox(height: 6),
            const Text(
              'ATTENZIONE: le percentuali molto alte dei mercati '
              '«OPPURE» sono stime matematiche su eventi ampi. '
              'Non dimostrano un’affidabilità storica del 94–98% '
              'e il mercato deve essere quotato esplicitamente '
              'dal bookmaker per essere utilizzabile.',
              key: Key('b69-or-market-estimates-warning'),
              style: TextStyle(color: Colors.amberAccent, fontSize: 11),
            ),
            const SizedBox(height: 10),
            ..._sportsOnlyPreview
                .where((forecast) => !_results.any(
                      (pick) => pick.match.fixtureId == forecast.match.fixtureId,
                    ))
                .take(math.max(0, _count - _results.length))
                .map((forecast) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${forecast.match.homeTeam} - '
                      '${forecast.match.awayTeam}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                  // B74: retain the competition in read-only estimates too.
                  // The grouped coupon view already displays it, but when
                  // real odds are unavailable only this preview is visible.
                  if (forecast.match.country.trim().isNotEmpty ||
                      forecast.match.league.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (forecast.match.country.trim().isNotEmpty)
                          GoalVdLineCouponMarketPolicy.displayCountry(
                            forecast.match.country,
                            forecast.match.league,
                          ).trim(),
                        if (forecast.match.league.trim().isNotEmpty)
                          forecast.match.league.trim(),
                      ].join(' • '),
                      key: const Key('b74-unquoted-forecast-competition'),
                      style: const TextStyle(
                        color: Colors.white54, fontSize: 11),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text('${forecast.market} · '
                      'stima del modello ${forecast.probability}% · '
                      'quota/mercato non confermati'
                      '${forecast.probability < _minimumCouponProbability ? ' · sotto soglia' : ''}',
                    style: const TextStyle(color: Colors.orangeAccent,
                      fontSize: 11)),
                  if (forecast.dualAnalysis != null) ...[
                    const SizedBox(height: 10),
                    DualEngineSummary(analysis: forecast.dualAnalysis!),
                  ],
                  // B70: quote assenti, proxy 503 e filtri bookmaker NON
                  // devono nascondere la diagnosi dei motori sportivi.
                  // Questa scheda resta soltanto consultiva; non puo'
                  // creare ne' modificare selezioni della schedina.
                  if (forecast.analysis.smartScore > 0) ...[
                    const SizedBox(height: 10),
                    GoalVdLineThreeBrainsExpansion(
                      fixtureId: forecast.match.fixtureId,
                      smartBet: forecast.analysis,
                      dual: forecast.dualAnalysis,
                      selectedMarket: forecast.market,
                      selectedProbability: forecast.probability,
                    ),
                  ],
                ],
              ),
            )),
          ],
          if (!_loading && _errors > 0) ...[
            const SizedBox(height: 12),
            Text(
              '$_errors controlli non riusciti (analisi o quote): '
              'dati insufficienti oppure errore temporaneo.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.orangeAccent, fontSize: 10),
            ),
          ],
          const SizedBox(height: 18),
          const Text(
            'Le probabilità sono stime statistiche e non garantiscono '
            'l’esito delle partite. Le quote sono utilizzate dopo il '
            'calcolo probabilistico per costruire il sistema di schedine.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white30, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }

  List<Widget> _groupedResultWidgets() {
    final widgets = <Widget>[];
    String? currentGroup;
    var position = 0;

    for (final item in _results) {
      final displayCountry = GoalVdLineCouponMarketPolicy.displayCountry(
        item.match.country,
        item.match.league,
      ).trim();
      final country = displayCountry.isEmpty
          ? 'Internazionale'
          : displayCountry;
      final league = item.match.league.trim().isEmpty
          ? 'Competizione'
          : item.match.league.trim();
      final group = '$country • $league';

      if (group != currentGroup) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: 6));
        }
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 9),
            child: Text(
              group,
              style: const TextStyle(
                color: Color(0xFF00C853),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
        currentGroup = group;
      }

      position++;
      widgets.add(_resultCard(item, position));
    }

    return widgets;
  }

  Widget _summary() {
    final risk = const GoalVdLineCouponRiskService().evaluate(
      _results.map((pick) => GoalVdLineCouponRiskSelection(
        fixtureId: pick.match.fixtureId.toString(),
        probabilityPercent: pick.probability.toDouble(),
        realOdd: pick.odd,
      )),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _summaryRow('Partite', '${_results.length}'),
          _summaryRow(
            'Quota totale',
            _totalOdd == null ? 'N/D' : _totalOdd!.toStringAsFixed(2),
          ),
          _summaryRow(
            'Probabilità media',
            '${_averageProbability.toStringAsFixed(1)}%',
          ),
          _summaryRow(
            'Smart Score medio',
            _averageSmartScore.toStringAsFixed(1),
          ),
          _summaryRow(
            'Combinata teorica',
            '${(_combinedProbability * 100).toStringAsFixed(2)}%',
          ),
          _summaryRow('Rischio indicativo', _riskLabel),
          if (_results.length >= 2) ...[
            const SizedBox(height: 9),
            GoalVdLineCouponRiskNotice(report: risk, compact: true),
          ],
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'La combinata moltiplica le probabilità stimate e assume '
              'indipendenza tra gli eventi. Non è una probabilità '
              'certificata né garantisce il risultato.',
              style: TextStyle(color: Colors.white54, fontSize: 10.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Colors.white54)),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultCard(_CouponPick item, int position) {
    // Independent of odds: always show the AI's top sporting forecast.
    // A different quoted pick is explicitly labeled as a coupon alternative.
    final rankedSports = _sportsMarketCandidates(item.analysis);
    final topSport = rankedSports.isEmpty ? null : rankedSports.first;
    // Preserve ALL modeled markets in the expandable analysis, even though
    // coupon selection is restricted to the core whitelist.
    final modelMarkets = <String, double>{
      for (final entry in _markets(item.analysis).entries)
        entry.key: entry.value.toDouble(),
      for (final candidate
          in GoalVdLineCouponMarketPolicy.analysisHandicaps(item.analysis))
        candidate.market: candidate.probability.toDouble(),
    };
    final quoted = <String, double>{
      if (item.odd != null && item.odd!.isFinite)
        item.market: item.odd!,
    };
    final opportunity = const GoalVdLineMarketOpportunityService().compare(
      sportingPercent: modelMarkets,
      country: item.match.country,
      league: item.match.league,
      history: _marketHistoryReadOnly,
      quotedOdds: quoted,
      selectedMarket: item.market,
    );
    final isQuotedAlternative =
        topSport != null && topSport.market != item.market;
    final probabilityColor = _probabilityColor(item.probability);
    final localAuditLabel = switch (item.auditorStatus) {
      'CONFERMATA' => 'SUPERATO',
      'CON RISERVA' => 'CON RISERVA',
      'SCONSIGLIATA' => 'NON SUPERATO',
      _ => 'NON ANCORA VERIFICATO',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: item.adaptive
              ? Colors.orangeAccent.withValues(alpha: 0.30)
              : Colors.white10,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '$position. ${item.match.homeTeam} - ${item.match.awayTeam}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (item.adaptive)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Text(
                    'ADATTIVA',
                    style: TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            GoalVdLineCouponMarketPolicy.displayCountry(
              item.match.country,
              item.match.league,
            ).trim().isEmpty
                ? item.match.league
                : '${GoalVdLineCouponMarketPolicy.displayCountry(item.match.country, item.match.league)} • ${item.match.league}',
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 13),
          if (isQuotedAlternative) ...[
            Text(
              'PRONOSTICO PRINCIPALE AI: '
              '${GoalVdLineMarketRelationService.displayMarket(topSport.market)} '
              '· ${topSport.probability}% (non modificato dalle quote)',
              style: const TextStyle(
                color: Color(0xFF69F0AE),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isQuotedAlternative
                          ? 'ALTERNATIVA QUOTATA PER LA SCHEDINA'
                          : 'PRONOSTICO PRINCIPALE AI',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      GoalVdLineMarketRelationService.displayMarket(
                        item.market,
                      ).replaceFirst(' · CASA ', '\nCASA '),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'PROBABILITÀ',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${item.probability}%',
                    style: TextStyle(
                      color: probabilityColor,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (item.hasLiveCalibration)
                    Text(
                      'CALIBRATA (da ${item.originalProbability}%)',
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 9,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.show_chart,
                  color: Colors.orangeAccent,
                  size: 18,
                ),
                const SizedBox(width: 7),
                Text(
                  item.odd == null
                      ? 'Quota bookmaker N/D'
                      : '@ ${item.odd!.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.bookmaker,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          if (SmartBetHighHandicapAlternativeService.needsAlternative(
            item.market,
          )) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('b62-high-handicap-alternative-coupon'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.3)),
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
                    'Alternativa informativa: non sostituisce automaticamente '
                    'la selezione della schedina.',
                    style: TextStyle(color: Colors.white54, fontSize: 10),
                  ),
                ],
              ),
            ),
          ],
          if (item.dualAnalysis != null) ...[
            const SizedBox(height: 12),
            DualEngineSummary(analysis: item.dualAnalysis!),
          ] else ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RAFFRONTO TRA LE DUE IA',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _loading
                        ? 'In preparazione: Diego AI viene elaborata dopo '
                              'la selezione definitiva delle partite.'
                        : 'Non disponibile: Diego AI non ha restituito '
                              'un confronto per questa partita.',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          GoalVdLineThreeBrainsExpansion(
            key: ValueKey('coupon-three-brains-${item.match.fixtureId}'),
            fixtureId: item.match.fixtureId,
            smartBet: item.analysis,
            dual: item.dualAnalysis,
            selectedMarket: item.market,
            selectedProbability: item.probability,
          ),

          TeamStatsExpansion(match: item.match),

          const SizedBox(height: 10),
          Text(
            'Smart Score: ${item.analysis.smartScore}',
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Controllo locale: $localAuditLabel',
            style: TextStyle(
              color: item.auditorStatus == 'SCONSIGLIATA'
                  ? Colors.redAccent
                  : item.auditorStatus == 'CON RISERVA'
                  ? Colors.orangeAccent
                  : item.auditorStatus == 'CONFERMATA'
                  ? const Color(0xFF00C853)
                  : Colors.white38,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          GoalVdLineMarketOpportunityPanel(report: opportunity),
          GoalVdLineExtraMarketsPanel(analysis: item.analysis),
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
              source: 'Crea Schedina',
              aiPrimaryMarket: topSport?.market,
              aiPrimaryProbability: topSport?.probability.toDouble(),
              probability: item.probability.toDouble(),
              odds: item.odd,
            ),
          ),
        ],
      ),
    );
  }
}
