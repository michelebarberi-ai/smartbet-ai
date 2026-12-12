import 'package:flutter/foundation.dart';

import '../ai/smartbet_rating_candidate.dart';
import '../ai/diego_context_candidate.dart';
import '../ai/goalvdline_autonomous_simulator.dart';
import '../models/match_model.dart';
import '../models/match_dossier.dart';
import '../models/goalvdline_match_engine_models.dart';
import 'goalvdline_b92_fixture_evidence.dart';
import 'goalvdline_brain_memory.dart';
import 'goalvdline_meta_candidate.dart';
import 'smartbet_analysis_history_store.dart';

typedef _SportsInput = ({int fixture, int home, int away, String competition,
  DateTime kickoff, DateTime cutoff, List<SmartBetRatingResult> ratings,
  List<SimulatorMatchEvidence> shots});
typedef _SportsOutput = ({SmartBetRatingForecast? smart,
  AutonomousSimulationReport? simulator});

_SportsOutput _evaluateSports(_SportsInput input) => (
  smart: const SmartBetRatingCandidate().predict(
    history: input.ratings, fixtureId: input.fixture, homeId: input.home,
    awayId: input.away, competition: input.competition, kickoff: input.kickoff,
    asOf: input.cutoff, neutral: false),
  simulator: const GoalVdLineAutonomousSimulator().simulate(
    history: input.shots, fixtureId: input.fixture, homeId: input.home,
    awayId: input.away, competition: input.competition, kickoff: input.kickoff,
    asOf: input.cutoff, neutral: false),
);

/// Local research capture at a fresh native Diego calculation, before odds.
/// No changes to B91 forecasts, no extra requests, no automatic promotion.
class GoalVdLineB92ResearchCapture {
  static final instance = GoalVdLineB92ResearchCapture();
  final _inFlight = <int>{};
  final _completed = <int>{};
  static const _maximumRemembered = 1000;
  final B92FixtureEvidenceCache cache;
  final DateTime Function() clock;
  GoalVdLineB92ResearchCapture({B92FixtureEvidenceCache? cache,
    DateTime Function()? clock})
    : cache = cache ?? B92FixtureEvidenceCache.instance,
      clock = clock ?? DateTime.now;

  Future<int> capture({required MatchModel match, required MatchDossier dossier,
      required GoalVdLineMatchEngineResult nativeDiego}) async {
    final kickoff = DateTime.tryParse(match.date);
    final now = clock().toUtc();
    if (kickoff == null || !kickoff.isUtc || !now.isBefore(kickoff) ||
        match.statusShort != 'NS' || match.fixtureId <= 0 || !match.hasTeamIds ||
        match.leagueId <= 0 || match.country.trim().isEmpty ||
        match.league.trim().isEmpty || !dossier.preMatchOnly ||
        dossier.fixtureId != match.fixtureId || dossier.homeTeamId != match.homeTeamId ||
        dossier.awayTeamId != match.awayTeamId ||
        dossier.competitionId != match.leagueId ||
        DateTime.tryParse(dossier.matchDate) != kickoff ||
        _completed.contains(match.fixtureId) || !_inFlight.add(match.fixtureId)) return 0;
    try {
      await cache.initialize();
      final domestic = match.leagueType == 'domestic' &&
        !match.isNational && !match.isFriendly && !match.isEuropeanCup;
      final input = (fixture: match.fixtureId, home: match.homeTeamId,
        away: match.awayTeamId, competition: '${match.leagueId}', kickoff: kickoff,
        cutoff: now, ratings: domestic ? cache.ratings(match.leagueId, now) :
          <SmartBetRatingResult>[],
        shots: domestic ? cache.shotHistory(match.leagueId, now) :
          <SimulatorMatchEvidence>[]);
      final sports = await compute(_evaluateSports, input);
      // Only typed, observed provider evidence is admitted. No numeric injury
      // or lineup effect is invented or counted a second time.
      final diego = dossier.dataConfidence > 0 && nativeDiego.dataConfidence > 0
        ? const DiegoContextCandidate().review(
          baseline: DiegoNativeBaseline(fixtureId: match.fixtureId,
            homeId: match.homeTeamId, awayId: match.awayTeamId,
            kickoff: kickoff, recordedAt: now, inputsKnownAt: now,
            homeExpectedGoals: nativeDiego.expectedHomeGoals,
            awayExpectedGoals: nativeDiego.expectedAwayGoals,
            restAlreadyIncluded: true),
          evidence: dossier.researchEvidence, asOf: now)
        : null;
      final recorded = clock().toUtc();
      if (recorded.isBefore(now) || !recorded.isBefore(kickoff)) return 0;
      final forecasts = <BrainForecast>[];
      void add(SmartBetAnalysisEngine engine, String version, String parameters,
          Map<String,double> values, {List<String> contextFacts = const []}) {
        for (final e in values.entries) {
          forecasts.add(BrainForecast(engine: engine, fixtureId: match.fixtureId,
            modelVersion: version, parameterVersion: parameters, market: e.key,
            country: match.country, league: match.league, kickoff: kickoff,
            recordedAt: recorded, inputsKnownAt: now,
            probability: e.value.clamp(0,1).toDouble(), contextFacts: contextFacts));
        }
      }
      Map<String,double> markets(double h, double d, double a, double over,
          double goal) => {'1':h,'X':d,'2':a,'OVER 2.5':over,
            'UNDER 2.5':1-over,'GOAL':goal,'NO GOAL':1-goal};
      final smart = sports.smart, sim = sports.simulator;
      if (smart != null) {
        add(SmartBetAnalysisEngine.smartBet, SmartBetRatingCandidate.modelVersion,
          SmartBetRatingCandidate.parameterVersion,
          markets(smart.homeWin,smart.draw,smart.awayWin,smart.over25,smart.bothScore));
      }
      if (diego != null) {
        final d = diego.restScenario;
        add(SmartBetAnalysisEngine.diego, DiegoContextCandidate.modelVersion,
          DiegoContextCandidate.parameterVersion,
          markets(d.home,d.draw,d.away,d.over25,d.bothScore),
          contextFacts: [
            for (final fact in diego.documented)
              '${fact.teamId} | ${fact.kind.name} | ${fact.observedAt.toUtc().toIso8601String()} | ${fact.source} | ${fact.statement}',
          ]);
      }
      if (sim != null) {
        add(SmartBetAnalysisEngine.simulator, GoalVdLineAutonomousSimulator.modelVersion,
          GoalVdLineAutonomousSimulator.parameterVersion, {
            for (final key in const ['1','X','2','OVER 2.5','UNDER 2.5','GOAL','NO GOAL'])
              key: sim.probabilities[key]!,
          });
      }

      // Persist native candidates before Meta; retries must never replace
      // earlier snapshots or use a different probability than the ledger.
      final store = BrainMemoryStore.instance;
      var count = await store.captureBundle(forecasts, observedAt: clock().toUtc());
      final first = await store.forecastsForFixture(match.fixtureId, asOf: clock().toUtc());
      final originals = first.where((f) =>
        f.kickoff == kickoff && f.country == match.country && f.league == match.league &&
        (switch (f.engine) {
          SmartBetAnalysisEngine.smartBet =>
            f.modelVersion == SmartBetRatingCandidate.modelVersion &&
            f.parameterVersion == SmartBetRatingCandidate.parameterVersion,
          SmartBetAnalysisEngine.diego =>
            f.modelVersion == DiegoContextCandidate.modelVersion &&
            f.parameterVersion == DiegoContextCandidate.parameterVersion,
          SmartBetAnalysisEngine.simulator =>
            f.modelVersion == GoalVdLineAutonomousSimulator.modelVersion &&
            f.parameterVersion == GoalVdLineAutonomousSimulator.parameterVersion,
          SmartBetAnalysisEngine.metaAi => false,
        })).toList();
      const marketsToReview = ['1','X','2','OVER 2.5','UNDER 2.5','GOAL','NO GOAL'];
      final complete = marketsToReview.every((m) =>
        originals.where((f) => f.market == m).length == 3);
      if (complete) {
        final history = <BrainExperience>[];
        final historyCutoff = clock().toUtc();
        for (final engine in GoalVdLineMetaCandidate.engines) {
          final f = originals.firstWhere((f) => f.engine == engine);
          history.addAll(await store.experiences(engine: engine,
            modelVersion: f.modelVersion, parameterVersion: f.parameterVersion,
            asOf: historyCutoff));
        }
        final metaAt = clock().toUtc();
        if (!metaAt.isBefore(historyCutoff) && metaAt.isBefore(kickoff)) {
          final meta = <BrainForecast>[];
          for (final market in marketsToReview) {
            final report = const GoalVdLineMetaCandidate().evaluate(
              forecasts: originals.where((f) => f.market == market).toList(),
              history: history, asOf: historyCutoff, autonomousSimulator: true);
            final p = report.exploratoryProbability;
            if (p == null) continue;
            meta.add(BrainForecast(engine: SmartBetAnalysisEngine.metaAi,
              fixtureId: match.fixtureId, modelVersion: GoalVdLineMetaCandidate.modelVersion,
              parameterVersion: GoalVdLineMetaCandidate.parameterVersion, market: market,
              country: match.country, league: match.league, kickoff: kickoff,
              recordedAt: metaAt, inputsKnownAt: historyCutoff, probability: p,
              reviewStatus: report.status.name));
          }
          count += await store.captureBundle(meta, observedAt: clock().toUtc());
          if (meta.length == marketsToReview.length) {
            if (_completed.length >= _maximumRemembered) _completed.clear();
            _completed.add(match.fixtureId);
          }
        }
      }
      return count;
    } finally {
      _inFlight.remove(match.fixtureId);
    }
  }
}
