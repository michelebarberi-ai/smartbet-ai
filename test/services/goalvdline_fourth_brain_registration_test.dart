import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/models/goalvdline_match_engine_models.dart';
import 'package:smartbet_ai_new/services/diego_ai_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_quoted_archive.dart';
import 'package:smartbet_ai_new/services/goalvdline_prediction_quality.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';
import 'package:smartbet_ai_new/services/diego_ai_market_probability_service.dart';
import 'package:smartbet_ai_new/services/dual_engine_analysis_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_central_learning_outbox.dart';
import 'package:smartbet_ai_new/services/goalvdline_four_engine_study.dart';
import 'package:smartbet_ai_new/services/goalvdline_native_forecast_study.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_registration_service.dart';

class _NativeDiego implements DiegoAiAnalysis {
  @override
  final MatchModel match;
  @override
  final FixtureMarketOdds? marketOdds;
  const _NativeDiego(this.match, {this.marketOdds});
  @override
  GoalVdLineMatchEngineResult get engine => const GoalVdLineMatchEngineResult(
    expectedHomeGoals: 1.6, expectedAwayGoals: 1, homeWinProbability: 0.5,
    drawProbability: 0.26, awayWinProbability: 0.24, over15Probability: 0.78,
    over25Probability: 0.56, over35Probability: 0.3, goalProbability: 0.64,
    dataConfidence: 75, predictionConfidence: 60, simulations: 20000, exactScores: [],
  );
  @override
  double get homeProbability => 0.5;
  @override
  double get drawProbability => 0.26;
  @override
  double get awayProbability => 0.24;
  @override
  double get goalProbability => 0.64;
  @override
  double get noGoalProbability => 0.36;
  @override
  double get over25Probability => 0.56;
  @override
  double get under25Probability => 0.44;
  @override
  double get over15Probability => 0.78;
  @override
  double get under15Probability => 0.22;
  @override
  double get expectedHomeGoals => 1.6;
  @override
  double get expectedAwayGoals => 1.0;
  @override
  int get dataConfidence => 75;
  @override
  List<DiegoAiMarketProbability> get markets => const [
    DiegoAiMarketProbability(market: 'UNDER 4.5', probability: 0.75),
    DiegoAiMarketProbability(market: 'OVER 4.5', probability: 0.25),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

MatchModel match() => MatchModel(
  fixtureId: 9191, homeTeamId: 1, awayTeamId: 2,
  homeTeam: 'Casa', awayTeam: 'Ospite', league: 'Serie A',
  leagueId: 135, country: 'Italy', countryCode: 'IT',
  date: '2026-11-20T20:00:00Z', leagueType: 'domestic',
  isEuropeanCup: false, isFriendly: false, isNational: false,
  aiWeight: 0.8, smartScore: 0,
  homeWin: 0, draw: 0, awayWin: 0, valueBet: '', odd: 0,
);

const smart = AnalysisResult(
  smartScore: 82,
  homeProbability: 54, drawProbability: 24, awayProbability: 22,
  goalProbability: 62, noGoalProbability: 38,
  over25Probability: 57, under25Probability: 43,
  over15Probability: 80, under15Probability: 20,
  expectedHomeGoals: 1.7, expectedAwayGoals: 1.2,
  dataConfidence: 78, prediction: '1',
  valueBet: '', risk: '', explanation: 'Storico originale',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('B97 freezes four priced readings without promoting a cheap original', () async {
    final fixture = match();
    final store = SmartBetAnalysisHistoryStore();
    final service = SmartBetAnalysisRegistrationService(store: store);
    final prices = {'UNDER 4.5': 1.20, 'OVER 1.5': 1.39};
    final catalogue = FixtureMarketOdds(
      fixtureId: fixture.fixtureId, matchWinner: null, bookmakerCount: 1,
      bestByOutcome: {
        for (final entry in prices.entries) entry.key: BestOdd(
          outcome: entry.key, odd: entry.value, bookmakerId: 1, bookmakerName: 'Test',
        ),
      },
    );
    final dual = DualEngineAnalysis(
      smartBet: smart, diego: _NativeDiego(fixture, marketOdds: catalogue),
      comparison: const DualEngineComparison(
        status: DualEngineAgreement.partial, smartBetMarket: 'OVER 1.5',
        smartBetProbability: 0.8, diegoMarket: 'UNDER 4.5', diegoProbability: 0.75,
        diegoClassification: 'SPORTS FORECAST - QUOTED ALTERNATIVE AVAILABLE',
      ),
    );
    await service.registerSelection(
      match: fixture, smartBet: smart, dualAnalysis: dual,
      smartBetMarket: 'OVER 1.5', smartBetProbabilityPercent: 80,
      smartBetDisplayedPercent: 77, smartBetOdd: 1.39, smartBetBookmaker: 'Test',
      recordedAt: DateTime.utc(2026, 11, 18), source: SmartBetAnalysisSource.aiCoupon,
    );
    final legacy = store.records.singleWhere((r) => r.engine == SmartBetAnalysisEngine.diego);
    expect(legacy.qualified, isFalse);
    expect(legacy.quotedOdd, 1.20);
    final picks = await GoalVdLineQuotedArchive.instance.read();
    expect(picks.map((p) => p.engine).toSet(), {'smartBet', 'diego', 'simulator', 'metaAi'});
    expect(picks.every((p) => p.market == 'OVER 1.5' && p.odd == 1.39), isTrue);
    final official = picks.singleWhere((p) => p.engine == 'smartBet');
    expect(official.original, 0.80);
    expect(official.probability, 0.77);
    final end = DateTime.utc(2026, 11, 21);
    await store.registerActualResult(fixtureId: fixture.fixtureId, homeGoals: 3,
        awayGoals: 2, updatedAt: end);
    final results = GoalVdLineQuotedResults.evaluate(
      picks: picks, history: store.records, asOf: end,
    );
    expect(results.values.every((r) => r.count == 1 && r.hits == 1), isTrue);
    final quality = GoalVdLinePredictionQuality.fromHistory(store.records, asOf: end);
    expect(quality.priced.single.engine, SmartBetAnalysisEngine.smartBet);
  });

  test('B85: SmartBet and simulator archive without Diego or Meta', () async {
    final fixture=match();
    final store=SmartBetAnalysisHistoryStore();
    final service=SmartBetAnalysisRegistrationService(store:store);
    final first=DateTime.utc(2026,11,18,10);
    await service.registerSelection(match:fixture,smartBet:smart,
      source:SmartBetAnalysisSource.analysis,recordedAt:first);
    final study=GoalVdLineNativeForecastStudy.instance;
    final initial=await study.read();
    final original=initial.where((r)=>!r.provenance.startsWith('B86_EXT_')).toList();
    expect(original,hasLength(24));
    final extended=initial.where((r)=>r.provenance.startsWith('B86_EXT_')).toList();
    expect(extended, isNotEmpty);
    expect(extended.where((r)=>r.market=='UNDER 4.5').map((r)=>r.engine).toSet(),
      {SmartBetAnalysisEngine.smartBet, SmartBetAnalysisEngine.simulator});
    expect(initial.every((r)=>r.engine==SmartBetAnalysisEngine.smartBet ||
      r.engine==SmartBetAnalysisEngine.simulator),isTrue);
    await service.registerSelection(match:fixture,smartBet:smart,
      source:SmartBetAnalysisSource.analysis,
      recordedAt:first.add(const Duration(hours:1)));
    final later=await study.read();
    expect(later,hasLength(initial.length));
    expect(later.where((r)=>!r.provenance.startsWith('B86_EXT_')),hasLength(24));
    expect(later.map((r)=>r.key).toSet(),initial.map((r)=>r.key).toSet());
    expect(later.every((r)=>r.recordedAt==first),isTrue);
    final known=DateTime.utc(2026,11,21);
    await store.registerActualResult(fixtureId:fixture.fixtureId,
      homeGoals:2,awayGoals:1,updatedAt:known);
    expect(study.evaluate(forecasts:later,outcomes:store.records,asOf:known),isEmpty);
    expect(study.evaluate(forecasts:later,outcomes:store.records,
      asOf:known.add(const Duration(seconds:1))),hasLength(initial.length));
  });

  test('B67: registration captures fourth AI even without bookmaker pick',
      () async {
    final fixture = match();
    final store = SmartBetAnalysisHistoryStore();
    final outbox = GoalVdLineCentralLearningOutbox(
      preferences: await SharedPreferences.getInstance(),
      clock: () => DateTime.utc(2026, 11, 18, 10),
    );
    await outbox.setConsent(true);
    final service = SmartBetAnalysisRegistrationService(
      store: store, centralOutbox: outbox,
    );
    final dual = DualEngineAnalysis(
      smartBet: smart,
      diego: _NativeDiego(fixture),
      comparison: const DualEngineComparison(
        status: DualEngineAgreement.unavailable,
        smartBetMarket: 'N/D',
        diegoMarket: 'N/D',
      ),
    );
    await service.registerSelection(
      match: fixture, smartBet: smart,
      source: SmartBetAnalysisSource.analysis, dualAnalysis: dual,
      recordedAt: DateTime.utc(2026, 11, 18, 10),
    );
    expect(store.records.where((r) =>
        r.engine == SmartBetAnalysisEngine.metaAi), hasLength(12));
    expect(store.records.where((r) =>
        r.engine == SmartBetAnalysisEngine.simulator), hasLength(12));
    expect(store.records.where((r) =>
        r.engine == SmartBetAnalysisEngine.diego), isEmpty);
    expect(store.records.every((r) => r.quotedOdd == null), isTrue);

    // Meta AI must NEVER be serialized for the existing two/three-engine
    // Neon API while the server schema only knows SmartBet/Diego/Simulator.
    final meta = store.records.firstWhere(
      (r) => r.engine == SmartBetAnalysisEngine.metaAi,
    );
    expect(outbox.pendingCount, 7);
    expect(await outbox.captureIfEligible(meta), isFalse);
    expect(outbox.pendingCount, 7);
    expect(outbox.pendingDrafts.every((p) => p.engine == 'simulator'), isTrue);

    final individual=GoalVdLineNativeForecastStudy.instance;
    final native=await individual.read();
    final original=native.where((r)=>!r.provenance.startsWith('B86_EXT_')).toList();
    expect(original,hasLength(48));
    expect(original.where((r)=>r.engine==SmartBetAnalysisEngine.smartBet),hasLength(12));
    expect(original.where((r)=>r.engine==SmartBetAnalysisEngine.diego),hasLength(12));
    final extended=native.where((r)=>r.provenance.startsWith('B86_EXT_')).toList();
    final under=extended.where((r)=>r.market=='UNDER 4.5').toList();
    expect(under,hasLength(4));
    expect(under.map((r)=>r.engine).toSet(),{
      SmartBetAnalysisEngine.smartBet,SmartBetAnalysisEngine.diego,
      SmartBetAnalysisEngine.simulator,SmartBetAnalysisEngine.metaAi});
    expect(under.every((r)=>r.valid),isTrue);
    expect(under.singleWhere((r)=>r.engine==SmartBetAnalysisEngine.diego).probability,0.75);
    expect(individual.evaluate(forecasts:native,outcomes:store.records,
      asOf:DateTime.utc(2026,11,21)),isEmpty);
    final study = GoalVdLineFourEngineStudy.instance;
    final snapshots = await study.read();
    expect(snapshots, hasLength(12));
    expect(snapshots.every((s) => s.probabilities.length == 4 && s.valid), isTrue);
    final asOf = DateTime.utc(2026, 11, 21);
    expect(study.evaluate(snapshots: snapshots, outcomes: store.records,
      asOf: asOf), isEmpty);
    await store.registerActualResult(fixtureId: fixture.fixtureId,
      homeGoals: 2, awayGoals: 1, updatedAt: asOf);
    final report = study.evaluate(snapshots: snapshots, outcomes: store.records,
      asOf: asOf);
    expect(report, hasLength(12));
    expect(individual.evaluate(forecasts:native,outcomes:store.records,
      asOf:asOf.add(const Duration(seconds:1))),hasLength(native.length));
    expect(report.every((s) => s.fixtures == 1 && s.brier.length == 4 &&
      !s.researchSample), isTrue);
    expect(study.evaluate(snapshots: snapshots, outcomes: store.records,
      asOf: DateTime.utc(2026, 11, 18)), isEmpty);
    final goal = snapshots.singleWhere((s) => s.market == 'GOAL');
    await study.capture(match: fixture, recordedAt: DateTime.utc(2026, 11, 18, 12),
      markets: const {'GOAL': [0.1, 0.1, 0.1, 0.1]},
      provenance: const {'GOAL': 'smartBet'});
    expect((await study.read()).singleWhere((s) => s.market == 'GOAL').probabilities,
      goal.probabilities);
  });
}
