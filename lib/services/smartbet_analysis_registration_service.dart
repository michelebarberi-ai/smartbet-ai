import 'package:flutter/foundation.dart';

import '../models/analysis_result.dart';
import '../models/match_model.dart';
import 'dual_engine_analysis_service.dart';
import 'goalvdline_quote_policy.dart';
import 'goalvdline_quoted_markets.dart';
import 'goalvdline_quoted_archive.dart';
import 'goalvdline_prediction_quality.dart';
import 'smartbet_analysis_comparison_store.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_shadow_learning_store.dart';
import 'smartbet_adaptive_decision_service.dart';
import 'smartbet_shadow_outcome_service.dart';
import 'smartbet_frozen_model_registration_store.dart';
import 'smartbet_simulation_shadow_capture_service.dart';
import 'smartbet_simulation_shadow_store.dart';
import 'goalvdline_central_learning_outbox.dart';
import 'smartbet_third_brain_capture_service.dart';
import 'goalvdline_fourth_brain_service.dart';
import 'goalvdline_third_brain_service.dart';
import 'goalvdline_native_forecast_study.dart';
import 'goalvdline_quote_lab_local_archive.dart';

export 'smartbet_analysis_history_store.dart' show SmartBetAnalysisSource;

class SmartBetAnalysisRegistrationService {
  final SmartBetAnalysisHistoryStore _store;

  final SmartBetAnalysisComparisonStore _comparisonStore;

  final SmartBetSimulationShadowCaptureService _simulationCapture;

  final GoalVdLineCentralLearningOutbox _centralOutbox;

  SmartBetAnalysisRegistrationService({
    SmartBetAnalysisHistoryStore? store,
    SmartBetAnalysisComparisonStore? comparisonStore,
    SmartBetSimulationShadowCaptureService? simulationCapture,
    GoalVdLineCentralLearningOutbox? centralOutbox,
  }) : _store = store ?? SmartBetAnalysisHistoryStore.instance,
       _comparisonStore =
           comparisonStore ?? SmartBetAnalysisComparisonStore.instance,
       _simulationCapture =
           simulationCapture ??
           SmartBetSimulationShadowCaptureService(
             store: SmartBetSimulationShadowStore.instance,
           ),
       _centralOutbox = centralOutbox ?? GoalVdLineCentralLearningOutbox.instance;

  Future<void> registerSelection({
    required MatchModel match,
    required AnalysisResult smartBet,
    required SmartBetAnalysisSource source,
    String? smartBetMarket,
    int? smartBetProbabilityPercent,
    double? smartBetOdd,
    String? smartBetBookmaker,
    int? smartBetDisplayedPercent,
    DualEngineAnalysis? dualAnalysis,
    DateTime? recordedAt,
  }) async {
    final matchDate = DateTime.tryParse(match.date);

    if (matchDate == null || match.fixtureId <= 0) {
      return;
    }

    // Independent odds research. Do not copy any engine forecast.
    try {
      await GoalVdLineQuoteLabLocalArchive.instance.captureCached(match);
    } catch (error) {
      debugPrint('B85 Quote Lab collection unavailable: $error');
    }
    final nativeClock = (recordedAt ?? DateTime.now()).toUtc();
    final comparison = dualAnalysis?.comparison;
    final nativeDiego = dualAnalysis?.diego?.match.fixtureId == match.fixtureId
        ? dualAnalysis?.diego : null;
    final diegoMarket = comparison?.diegoMarket.trim() ?? '';
    final probability = comparison?.diegoProbability;
    // A missing SmartBet pick can make the pair unavailable while Diego
    // still has a native, qualified choice for this exact fixture.
    final independentDiego = comparison?.status == DualEngineAgreement.unavailable &&
        comparison?.smartBetMarket.trim().toUpperCase() == 'N/D' &&
        nativeDiego?.match.fixtureId == match.fixtureId &&
        probability != null && probability.isFinite &&
        probability >= 0 && probability <= 1;
    final hasDiegoChoice = comparison != null &&
        (dualAnalysis?.diego == null || nativeDiego != null) &&
        diegoMarket.isNotEmpty && diegoMarket.toUpperCase() != 'N/D' &&
        (comparison.status != DualEngineAgreement.unavailable || independentDiego);

    // ============================================================
    // SMARTBET
    // ============================================================

    final resolvedSmartBetMarket = smartBetMarket?.trim().isNotEmpty == true
        ? smartBetMarket!.trim()
        : comparison?.smartBetMarket ?? '';

    final resolvedSmartBetProbability = smartBetProbabilityPercent != null
        ? _percentToProbability(smartBetProbabilityPercent)
        : comparison?.smartBetProbability;

    final prices = GoalVdLineQuotedMarkets(
      fixtureId: match.fixtureId, catalogue: nativeDiego?.marketOdds,
      explicitMarket: resolvedSmartBetMarket, explicitOdd: smartBetOdd,
      explicitBookmaker: smartBetBookmaker,
    );
    final selectedPrice = prices.observedFor(resolvedSmartBetMarket);
    SmartBetAnalysisRecord? smartBetRecord;

    if (resolvedSmartBetMarket.trim().isNotEmpty &&
        resolvedSmartBetMarket.trim().toUpperCase() != 'N/D') {
      smartBetRecord = await _store.registerAnalysis(
        engine: SmartBetAnalysisEngine.smartBet,
        source: source,
        fixtureId: match.fixtureId,
        homeTeam: match.homeTeam,
        awayTeam: match.awayTeam,
        league: match.league,
        country: match.country,
        matchDate: matchDate,
        market: resolvedSmartBetMarket,
        probability: resolvedSmartBetProbability,
        smartScore: smartBet.smartScore,
        quotedOdd: smartBetOdd ?? selectedPrice?.odd,
        recordedAt: recordedAt,
      );

      await _captureShadow(smartBetRecord);
      await _captureCentralDraft(smartBetRecord);

      if (smartBetRecord != null) {
        await _simulationCapture.capture(
          match: match,
          smartBet: smartBet,
          record: smartBetRecord,
          // Keep the probability-only snapshot when no official Diego pick exists.
          diego: hasDiegoChoice ? null : nativeDiego,
          history: _store.records,
          recordedAt: recordedAt,
        );
      }
    }

    // ============================================================
    // B66: THIRD ENGINE (prospective, outcome-verifiable, no live selection)
    // ============================================================
    // Capture even when no qualified Diego pick exists: the mathematical
    // simulator can use the legitimate pre-match SmartBet xG on its own.
    List<SmartBetAnalysisRecord> nativeSimulator = const [];
    List<SmartBetAnalysisRecord> nativeMeta = const [];
    try {
      final simulatorRecords =
          await SmartBetThirdBrainCaptureService(store: _store).capture(
        match: match,
        smartBet: smartBet,
        diego: nativeDiego,
        source: source,
        recordedAt: nativeClock,
        expanded: true,
      );
      nativeSimulator = simulatorRecords;
      // Preserve the existing central sync scope; new comparison markets
      // are local observations only.
      await _centralOutbox.captureBatchIfEligible(simulatorRecords.where(
        (record) => SmartBetThirdBrainCaptureService.supportedMarkets.contains(record.market),
      ).toList());
    } catch (error) {
      // A simulator/history issue must not block the official two engines.
      debugPrint('GoalVdLine simulator history unavailable: $error');
    }

    // ============================================================
    // B67: FOURTH BRAIN / dependent ensemble (strictly SHADOW)
    // ============================================================
    // Uses both independent sporting distributions and, if available,
    // a dependency-aware simulator estimate. Does not touch official picks.
    try {
      nativeMeta = await const GoalVdLineFourthBrainService().capture(
        store: _store,
        match: match,
        smartBet: smartBet,
        diego: nativeDiego,
        source: source,
        recordedAt: nativeClock,
        expanded: true,
      );
    } catch (error) {
      debugPrint('GoalVdLine meta AI shadow unavailable: $error');
    }

    // ============================================================
    // DIEGO
    // ============================================================
    //
    // unavailable:
    //   conserva la scelta Diego autonoma solo se documentata dal motore.
    //
    // noSelection:
    //   Diego ha comunque prodotto una previsione statistica.
    //   La salviamo con qualified=false ed entra nella coppia
    //   SmartBet/Diego.
    //
    // agree / partial / diverge:
    //   confronto sportivo. La quota va controllata separatamente.
    // ============================================================

    // Only current records from this calculation: do not copy old official
    // selections or previously saved simulator/Meta snapshots as new forecasts.
    try {
      Map<String,double> current(List<SmartBetAnalysisRecord> records) => {
        for(final r in records)
          if(r.fixtureId==match.fixtureId && r.firstSeenAt==nativeClock &&
            r.prospectiveEligible && r.probability!=null) r.market:r.probability!,
      };
      final sim=current(nativeSimulator),meta=current(nativeMeta);
      await GoalVdLineNativeForecastStudy.instance.capture(
        match:match,recordedAt:nativeClock,
        distributions:{
          SmartBetAnalysisEngine.smartBet:
            GoalVdLineFourthBrainService.smartBetMarkets(smartBet,expanded:true),
          if(nativeDiego!=null && nativeDiego.match.fixtureId==match.fixtureId)
            SmartBetAnalysisEngine.diego:
              GoalVdLineFourthBrainService.diegoMarkets(nativeDiego,expanded:true),
          SmartBetAnalysisEngine.simulator:sim,
          SmartBetAnalysisEngine.metaAi:meta,
        },
        provenance:{
          SmartBetAnalysisEngine.smartBet:'B85_SMARTBET_NATIVE',
          SmartBetAnalysisEngine.diego:'B85_DIEGO_NATIVE',
          if(sim.isNotEmpty) SmartBetAnalysisEngine.simulator:
            nativeSimulator.firstWhere((r)=>r.firstSeenAt==nativeClock).classification??'',
          if(meta.isNotEmpty) SmartBetAnalysisEngine.metaAi:
            nativeMeta.firstWhere((r)=>r.firstSeenAt==nativeClock).classification??'',
        });
    } catch(error) {
      debugPrint('B85 native research unavailable: $error');
    }

    // B86: record genuinely new full-time markets before kickoff using the
    // same input adapters as the UI. Separate provenance; no official history
    // or central outbox mutation and no calibrated selection promotion.
    try {
      final kickoff = DateTime.tryParse(match.date);
      final status = match.statusShort.trim().toUpperCase();
      if (kickoff != null && nativeClock.isBefore(kickoff) &&
          (status.isEmpty || status == 'NS')) {
        final diego = nativeDiego?.match.fixtureId == match.fixtureId ? nativeDiego : null;
        final simulation = const GoalVdLineThirdBrainService().evaluate(
          smartBet: smartBet, diego: diego);
        final a = GoalVdLineFourthBrainService.smartBetComparisonMarkets(smartBet);
        final b = diego == null ? <String,double>{} :
          GoalVdLineFourthBrainService.diegoComparisonMarkets(diego);
        final c = GoalVdLineFourthBrainService.simulatorComparisonMarkets(simulation);
        final origin = simulation == null ? null :
          simulation.sharesDiegoInputs ? 'diego' : 'smartBet';
        final report = const GoalVdLineFourthBrainService().evaluate(
          fixtureId: match.fixtureId,country: match.country,league: match.league,
          kickoffAt: kickoff,asOf: nativeClock,smartBet: a,diego: b,simulator: c,
          simulatorInputSource: origin,nativeComparison: true,expanded: true,
          historicalRecords: _store.records);
        // Keep the first actually quotable result per fixture and engine,
        // outside the old 7/12-outcome research bundles.
        try {
          final displayed = smartBetDisplayedPercent == null
              ? resolvedSmartBetProbability : smartBetDisplayedPercent / 100;
          final verified = !smartBet.hasSportsAuditVeto && smartBet.smartScore > 0 &&
              (smartBetOdd != null || (smartBet.hasVerifiedSportsAudit &&
              comparison != null && comparison.smartBetMarket != 'N/D'));
          final picks = <SmartBetAnalysisEngine,QuotedForecast?>{
            SmartBetAnalysisEngine.smartBet:
              !verified || displayed == null || resolvedSmartBetProbability == null
                ? null : prices.best({resolvedSmartBetMarket:displayed},
                    officialMarket:resolvedSmartBetMarket),
            SmartBetAnalysisEngine.diego: prices.best(b),
            SmartBetAnalysisEngine.simulator: prices.best(c),
            SmartBetAnalysisEngine.metaAi: prices.best({
              for (final f in report.forecasts) f.market:f.probability,
            }),
          };
          final rows = <GoalVdLineQuotedPick>[];
          for (final entry in picks.entries) {
            final pick = entry.value;
            if (pick == null) continue;
            rows.add(GoalVdLineQuotedPick(
              fixtureId:match.fixtureId, engine:entry.key.name,
              source:source.name, captured:nativeClock, kickoff:kickoff,
              market:pick.market, probability:pick.probability,
              original:entry.key == SmartBetAnalysisEngine.smartBet
                  ? resolvedSmartBetProbability! : pick.probability,
              odd:pick.price.odd, bookmaker:pick.price.bookmaker,
            ));
          }
          await GoalVdLineQuotedArchive.instance.save(rows);
        } catch (error) {
          debugPrint('Priced comparison unavailable: $error');
        }
        Map<String,double> extended(Map<String,double> values) => {
          for (final entry in values.entries)
            if (GoalVdLineFourthBrainService.comparisonMarkets.contains(entry.key) &&
                !GoalVdLineFourthBrainService.expandedMarkets.contains(entry.key))
              entry.key:entry.value,
        };
        await GoalVdLineNativeForecastStudy.instance.capture(
          match:match,recordedAt:nativeClock,
          distributions:{
            SmartBetAnalysisEngine.smartBet:extended(a),
            SmartBetAnalysisEngine.diego:extended(b),
            SmartBetAnalysisEngine.simulator:extended(c),
            SmartBetAnalysisEngine.metaAi:extended({
              for(final f in report.forecasts) f.market:f.probability,
            }),
          },
          provenance:{
            SmartBetAnalysisEngine.smartBet:'B86_EXT_SMARTBET_V1',
            SmartBetAnalysisEngine.diego:'B86_EXT_DIEGO_V1',
            SmartBetAnalysisEngine.simulator:'B86_EXT_SIM_${origin??'NONE'}_V1',
            SmartBetAnalysisEngine.metaAi:'B86_EXT_META_${origin??'NONE'}_V1',
          });
      }
    } catch(error) {
      debugPrint('B86 extended native research unavailable: $error');
    }

    if (comparison == null || !hasDiegoChoice) return;

    // An alternative with a quote does not qualify Diego's primary forecast.
    final nativePrice = GoalVdLineQuotedMarkets(
      fixtureId: match.fixtureId, catalogue: nativeDiego?.marketOdds,
    ).observedFor(diegoMarket);
    final qualified = comparison.status != DualEngineAgreement.noSelection &&
        GoalVdLineQuotePolicy.isPlayable(comparison.diegoOdd) &&
        (nativeDiego == null || nativePrice?.odd == comparison.diegoOdd);
    final lowPrice = nativePrice != null &&
        !GoalVdLineQuotePolicy.isPlayable(nativePrice.odd) ? nativePrice.odd : null;

    final diegoRecord = await _store.registerAnalysis(
      engine: SmartBetAnalysisEngine.diego,
      source: source,
      fixtureId: match.fixtureId,
      homeTeam: match.homeTeam,
      awayTeam: match.awayTeam,
      league: match.league,
      country: match.country,
      matchDate: matchDate,
      market: diegoMarket,
      probability: comparison.diegoProbability,
      confidence: comparison.diegoMarketConfidence,
      classification: comparison.diegoClassification,
      qualified: qualified,
      quotedOdd: qualified ? comparison.diegoOdd : lowPrice,
      recordedAt: recordedAt,
    );

    await _captureShadow(diegoRecord);
    await _captureCentralDraft(diegoRecord);

    if (diegoRecord != null && nativeDiego != null) {
      await _simulationCapture.capture(
        match: match,
        smartBet: smartBet,
        record: diegoRecord,
        diego: nativeDiego,
        diegoMarket: diegoRecord.market,
        history: _store.records,
        recordedAt: recordedAt,
      );
    }

    // ============================================================
    // COPPIA SMARTBET ↔ DIEGO
    // ============================================================
    //
    // La coppia viene costruita usando i record realmente
    // persistiti. In questo modo:
    //
    // - dedup e normalizzazione restano una responsabilità
    //   dello HistoryStore;
    // - il ComparisonStore non deve ricostruire abbinamenti
    //   a posteriori;
    // - più mercati della stessa fixture possono mantenere
    //   coppie distinte e corrette.
    // ============================================================

    if (smartBetRecord != null && diegoRecord != null &&
        comparison.status != DualEngineAgreement.unavailable) {
      await _comparisonStore.registerPair(
        smartBet: smartBetRecord,
        diego: diegoRecord,
        source: source,
        recordedAt: recordedAt,
      );
    }
  }

  Future<void> _captureCentralDraft(SmartBetAnalysisRecord? record) async {
    try {
      await _centralOutbox.captureIfEligible(record);
    } catch (error) {
      // La coda opzionale non deve mai bloccare le analisi.
      debugPrint('GoalVdLine local learning queue unavailable: $error');
    }
  }

  Future<void> _captureShadow(SmartBetAnalysisRecord? record) async {
    if (record == null) return;

    try {
      if (!record.prospectiveEligible ||
          record.status != SmartBetAnalysisStatus.pending) {
        return;
      }

      final probability = record.probability;

      if (probability == null ||
          !probability.isFinite ||
          probability < 0 ||
          probability > 1) {
        return;
      }

      final priced = GoalVdLinePredictionQuality.hasPrice(record);
      final history = priced
          ? GoalVdLinePredictionQuality.fromHistory(_store.records,
              asOf: record.firstSeenAt).priced
          : _store.records;
      final shadowStore = SmartBetShadowLearningStore.instance;

      await shadowStore.initialize();

      // Non rivalutare una previsione già acquisita.
      if (shadowStore.predictions.any(
        (prediction) => prediction.key == record.key,
      )) {
        return;
      }

      final outcomes = const SmartBetShadowOutcomeService().evaluate(
        history: history,
        predictions: shadowStore.predictions
            .where((p) => p.pricedTraining == priced).toList(),
      );

      // Il servizio adattivo applica il cutoff temporale.
      final decision = const SmartBetAdaptiveDecisionService().evaluate(
        engine: record.engine,
        market: record.market,
        probability: probability,
        asOf: record.firstSeenAt,
        records: history,
        outcomes: outcomes,
        fixtureId: record.fixtureId,
      );

      // Cerca un modello shadow realmente registrato
      // prima della previsione. Nessuna attivazione live.
      SmartBetFrozenModelRegistration? selectedModel;

      try {
        final registry = SmartBetFrozenModelRegistrationStore();
        await registry.initialize();

        final eligible =
            registry.registrations
                .where(
                  (entry) =>
                      entry.model.engine == record.engine &&
                      normalizeAnalysisMarket(entry.model.market) ==
                          normalizeAnalysisMarket(record.market) &&
                      entry.model.frozenAt.toUtc().isBefore(
                        record.firstSeenAt.toUtc(),
                      ) &&
                      entry.registeredAt.toUtc().isBefore(
                        record.firstSeenAt.toUtc(),
                      ),
                )
                .toList()
              ..sort((a, b) => b.registeredAt.compareTo(a.registeredAt));

        // Se due modelli condividono la registrazione più
        // recente, non scegliamo arbitrariamente.
        if (eligible.isNotEmpty &&
            (eligible.length == 1 ||
                eligible.first.registeredAt.isAfter(
                  eligible[1].registeredAt,
                ))) {
          selectedModel = eligible.first;
        }
      } catch (error) {
        // Il registro modelli non deve bloccare lo shadow.
        debugPrint('SmartBet model binding unavailable: $error');
      }

      await shadowStore.capture(
        record: record,
        history: history,
        trialProbability: decision.trialProbability,
        trialEligible: decision.eligibleForTrial,
        decisionStatus: decision.status.name,
        registeredShadowModel: priced ? null : selectedModel,
        pricedTraining: priced,
      );
    } catch (error) {
      // Un problema nello shadow non blocca la registrazione.
      debugPrint('SmartBet shadow learning error: $error');
    }
  }

  double _percentToProbability(int value) {
    return value.clamp(0, 100) / 100.0;
  }
}
