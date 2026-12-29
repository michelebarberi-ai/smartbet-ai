import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/models/match_dossier.dart';
import 'package:smartbet_ai_new/models/smartbet_origin.dart';
import 'package:smartbet_ai_new/services/match_dossier_builder.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';
import 'package:smartbet_ai_new/services/smartbet_ai_service.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_cache.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_registration_service.dart';
import 'package:smartbet_ai_new/services/smartbet_diagnostic_export_service.dart';
import 'package:smartbet_ai_new/services/smartbet_run_counts.dart';
import 'package:smartbet_ai_new/services/smartbet_simulation_shadow_capture_service.dart';
import 'package:smartbet_ai_new/services/smartbet_simulation_shadow_store.dart';
import 'package:smartbet_ai_new/widgets/smartbet_origin_panel.dart';

final at = DateTime.utc(2026, 12, 10, 14);
final kickoff = at.add(const Duration(hours: 4));
MatchModel match() => MatchModel.fromApi({
  'fixture': {
    'id': 99,
    'date': kickoff.toIso8601String(),
    'status': {'short': 'NS'},
  },
  'teams': {
    'home': {'id': 10, 'name': 'Home'},
    'away': {'id': 20, 'name': 'Away'},
  },
  'league': {'id': 39, 'name': 'League', 'country': 'Italy'},
});
MatchDossier dossier() => MatchDossier(
  fixtureId: 99,
  homeTeam: 'Home',
  awayTeam: 'Away',
  homeTeamId: 10,
  awayTeamId: 20,
  matchDate: kickoff.toIso8601String(),
  competition: 'League',
  competitionId: 39,
  country: 'Italy',
  homeCurrentLeague: 'League',
  homeCurrentLeagueId: 39,
  awayCurrentLeague: 'League',
  awayCurrentLeagueId: 39,
  homeStatistics: const {},
  awayStatistics: const {},
  homeForm: const {},
  awayForm: const {},
  homeVenue: const {},
  awayVenue: const {},
  news: const [],
  injuries: const [],
  suspensions: const [],
  probableLineups: const [],
  marketInformation: const [],
  headToHead: const [],
  dataConfidence: 81,
  preMatchOnly: true,
);

class _Dossier extends Fake implements MatchDossierBuilder {
  _Dossier(this.buildIt);
  final Future<MatchDossier?> Function() buildIt;
  @override
  Future<MatchDossier?> build(
    MatchModel match, {
    bool backtestSafe = false,
    int backtestCurrentSeasonMinMatches = 3,
  }) => buildIt();
  @override
  void dispose() {}
}

class _Odds extends Fake implements OddsService {
  int calls = 0;
  @override
  Future<MatchOdds?> getMatchWinnerOdds({
    required int fixtureId,
    String? bookmakerName,
  }) async {
    calls++;
    throw Exception('private odds response');
  }

  @override
  void dispose() {}
}

const local = AnalysisResult(
  origin: SmartBetOrigin(SmartBetSource.local, homeGames: 8, awayGames: 10),
  smartScore: 63,
  homeProbability: 52,
  drawProbability: 26,
  awayProbability: 22,
  expectedHomeGoals: 1.55,
  expectedAwayGoals: 1.1,
  over25Probability: 53,
  prediction: '1',
  valueBet: '',
  risk: '',
  explanation: '',
);
const valid =
    '{"success":true,"analysis":{"homeProbability":46,"drawProbability":30,"awayProbability":24,"confidence":68,"prediction":"1"}}';

void main() {
  late _Odds odds;
  late int calls;
  final store = SmartBetRunCounts.instance;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    SmartBetAiService.resetPauseForTests();
    odds = _Odds();
    calls = 0;
  });
  SmartBetAiService service({
    Future<http.Response> Function()? send,
    Future<MatchDossier?> Function()? build,
    AnalysisResult base = local,
  }) {
    final ai = SmartBetAiService(
      localAnalyze: (_) async => base,
      dossierBuilder: _Dossier(build ?? () async => dossier()),
      oddsService: odds,
      client: MockClient((_) async {
        calls++;
        return send == null ? http.Response(valid, 200) : await send();
      }),
    );
    addTearDown(ai.dispose);
    return ai;
  }

  test(
    'advanced retains its own dossier, even when the odds feed fails',
    () async {
      final r = await service().analyzeMatch(match());
      expect(r.origin.source, SmartBetSource.advanced);
      expect(r.origin.dossierQuality, 81);
      expect(r.dataConfidence, 81);
      expect(r.origin.homeGames, 8);
      expect(r.homeProbability, 46);
      expect(r.over25Probability, 53);
      expect(r.hasVerifiedSportsAudit, isFalse);
      expect(odds.calls, 1);
      expect(calls, 1);
      expect((await store.read()).single.source, SmartBetSource.advanced);
    },
  );
  test(
    'missing and thrown dossiers never cause HTTP or a fictitious score',
    () async {
      for (final broken in [false, true]) {
        final result = await service(
          build: () async {
            if (broken) throw StateError('sensitive');
            return null;
          },
        ).analyzeMatch(match());
        expect(result.origin.source, SmartBetSource.fallback);
        expect(
          result.origin.issue,
          broken ? SmartBetIssue.dossierError : SmartBetIssue.missingDossier,
        );
        expect(result.origin.dossierQuality, isNull);
        expect(result.origin.awayGames, 10);
        expect(result.dataConfidence, 0);
        expect(result.shouldBet, isFalse);
        expect(result.explanation, isNot(contains('sensitive')));
      }
      expect(calls, 0);
    },
  );
  test('only a valid 1X2 vector and confidence can become advanced', () async {
    for (final json in [
      '{}',
      'not JSON',
      '[]',
      '{"success":true,"analysis":{}}',
      valid.replaceFirst('46', '47'),
      valid.replaceFirst('46', '-1'),
      valid.replaceFirst('68', '101'),
      valid.replaceFirst('46', '"46"'),
    ]) {
      final r = await service(
        send: () async => http.Response(json, 200),
      ).analyzeMatch(match());
      expect(r.origin.issue, SmartBetIssue.invalidResponse);
      expect(r.origin.dossierQuality, 81);
      expect(r.homeProbability, 52);
      expect(r.dataConfidence, 0);
      expect(r.sportsAuditStatus, 'NOT_RUN');
    }
    expect(odds.calls, 0);
  });
  test(
    'provider rejection and cooldown are different events across services',
    () async {
      final first = await service(
        send: () async => http.Response(
          '{"success":false,"code":"AI_BILLING_UNAVAILABLE","error":"private text"}',
          503,
        ),
      ).analyzeMatch(match());
      final next = await service().analyzeMatch(match());
      expect(calls, 1);
      expect(first.origin.issue, SmartBetIssue.billing);
      expect(first.origin.paused, isFalse);
      expect(first.origin.dossierQuality, 81);
      expect(first.dataConfidence, 0);
      expect(first.explanation, isNot(contains('private')));
      expect(next.origin.paused, isTrue);
      expect(next.origin.issue, SmartBetIssue.billing);
      expect(next.origin.dossierQuality, isNull);
      final report = SmartBetOriginReport(
        await store.read(),
        [],
        DateTime.now(),
      );
      expect(report.total, 2);
      expect(report.paused, 1);
      expect(report.causes, {SmartBetIssue.billing: 1});
      expect(report.fallback, 2);
      expect(jsonEncode(await store.read()), isNot(contains('private')));
      SmartBetAiService.resetPauseForTests();
      expect(
        (await service().analyzeMatch(match())).origin.source,
        SmartBetSource.advanced,
      );
    },
  );
  test(
    'an in-flight dossier respects a pause triggered by another request',
    () async {
      final ready = Completer<void>(), done = Completer<MatchDossier?>();
      final waiting = service(
        build: () {
          ready.complete();
          return done.future;
        },
      ).analyzeMatch(match());
      await ready.future;
      final busy = await service(
        send: () async => http.Response('busy', 429),
      ).analyzeMatch(match());
      expect(busy.origin.issue, SmartBetIssue.busy);
      done.complete(dossier());
      final result = await waiting;
      expect(result.origin.paused, isTrue);
      expect(result.origin.dossierQuality, 81);
      expect(calls, 1);
    },
  );
  test(
    'access, provider, connection and timeout failures use safe categories',
    () async {
      expect(
        SmartBetIssue.backend(503, 'AI_PROVIDER_UNAVAILABLE', ''),
        SmartBetIssue.provider,
      );
      expect(
        SmartBetIssue.backend(503, 'AI_RATE_LIMITED', ''),
        SmartBetIssue.busy,
      );
      expect(SmartBetIssue.backend(503, '', ''), SmartBetIssue.unavailable);
      expect(
        SmartBetIssue.backend(429, 'insufficient_quota', ''),
        SmartBetIssue.billing,
      );
      for (final issue in [
        SmartBetIssue.network,
        SmartBetIssue.timeout,
        SmartBetIssue.access,
        SmartBetIssue.rejected,
      ]) {
        final result = await service(
          send: () async {
            if (issue == SmartBetIssue.network)
              throw http.ClientException('sensitive');
            if (issue == SmartBetIssue.timeout)
              throw TimeoutException('sensitive');
            return http.Response(
              '{"success":false,"error":"sensitive"}',
              issue == SmartBetIssue.access ? 401 : 200,
            );
          },
        ).analyzeMatch(match());
        expect(result.origin.issue, issue);
        expect(result.explanation, isNot(contains('sensitive')));
        expect(result.origin.source, SmartBetSource.fallback);
      }
    },
  );
  test(
    'late fallback preserves a fresh advanced result and its expiry',
    () async {
      final advanced = await service().analyzeMatch(match());
      final fallback = await service(
        build: () async => null,
      ).analyzeMatch(match());
      final cache = SmartBetAnalysisCache();
      final later = at.add(const Duration(minutes: 2));
      final expired = at.add(const Duration(minutes: 21));
      await cache.write(99, advanced, now: at);
      await cache.write(99, fallback, now: later);
      final disk = SmartBetAnalysisCache();
      expect(
        (await disk.read(99, now: later))!.origin.source,
        SmartBetSource.advanced,
      );
      expect(await disk.read(99, now: expired), isNull);
      await disk.write(99, fallback, now: expired);
      expect(
        (await disk.read(99, now: expired))!.origin.source,
        SmartBetSource.fallback,
      );
      expect(calls, 1);
    },
  );

  test(
    'no valid local result counts as unavailable and never as a fallback',
    () async {
      const empty = AnalysisResult(
        smartScore: 0,
        homeProbability: 0,
        drawProbability: 0,
        awayProbability: 0,
        prediction: '',
        valueBet: '',
        risk: '',
        explanation: '',
      );
      final r = await service(
        build: () async => null,
        base: empty,
      ).analyzeMatch(match());
      expect(r.origin.source, SmartBetSource.unavailable);
      final report = SmartBetOriginReport(
        await store.read(),
        [],
        DateTime.now(),
      );
      expect(report.unavailable, 1);
      expect(report.fallback, 0);
    },
  );
  test(
    'cache and export preserve first source without counting new requests',
    () async {
      final result = await service(
        send: () async => http.Response('private', 401),
      ).analyzeMatch(match());
      final cache = SmartBetAnalysisCache();
      await cache.write(99, result, now: at);
      for (final source in [cache, SmartBetAnalysisCache()]) {
        final cached = (await source.read(99, now: at))!;
        expect(cached.origin.cached, isTrue);
        expect(cached.origin.dossierQuality, 81);
        expect(cached.origin.issue, SmartBetIssue.access);
        expect(cached.dataConfidence, 0);
        expect(cached.origin.homeGames, 8);
        await store.add(cached.origin);
      }
      expect(result.origin.cached, isFalse);
      final shadows = SmartBetSimulationShadowStore();
      final registration = SmartBetAnalysisRegistrationService(
        store: SmartBetAnalysisHistoryStore(),
        simulationCapture: SmartBetSimulationShadowCaptureService(
          store: shadows,
        ),
      );
      final first = (await cache.read(99, now: at))!;
      for (final item in [first, local]) {
        await registration.registerSelection(
          match: match(),
          smartBet: item,
          source: SmartBetAnalysisSource.analysis,
          smartBetMarket: '1',
          smartBetProbabilityPercent: 52,
          recordedAt: at,
        );
      }
      final raw = shadows.snapshots.single.toJson();
      final row = SmartBetSimulationShadowSnapshot.fromJson(raw);
      expect(row.origin.cached, isTrue);
      expect(row.origin.source, SmartBetSource.fallback);
      expect(row.origin.dossierQuality, 81);
      expect(row.dataQuality, 0);
      expect(row.originalProbabilities['1'], 0.52);
      final payload = SmartBetDiagnosticPayloadBuilder.build(
        generatedAt: at,
        learningEnabled: false,
        markets: [],
        comparisons: [],
        shadow: [],
        snapshots: [],
        runs: await store.read(),
        scorers: [],
        savedPredictions: [],
        simulations: [raw],
        simulationAudit: {},
      );
      expect(payload['data']['smartBetRunsV1'].single['count'], 1);
      expect(
        payload['data']['matchSimulationSnapshots'].single['originV1']['issue'],
        'access',
      );
      expect(jsonEncode(payload), isNot(contains('private')));
      final old = SmartBetSimulationShadowSnapshot.fromJson(
        {...raw}..remove('originV1'),
      );
      expect(old.origin.source, SmartBetSource.unknown);
      expect(old.toJson().containsKey('originV1'), isFalse);
      final report = SmartBetOriginReport([], [old], at);
      expect(report.first, {SmartBetSource.unknown: 1});
      expect(report.total, 0);
      expect(report.summary, contains('Origine non registrata · 1'));
      final newer = SmartBetSimulationShadowSnapshot.fromJson({
        ...raw,
        'originV1': {'source': 'other'},
      });
      expect(newer.origin.source, SmartBetSource.unknown);
    },
  );

  test(
    'the Italian month, concurrency, 31 days and clearing history',
    () async {
      final window = DateTime.utc(2026, 11, 30, 23);
      final before = window.subtract(const Duration(seconds: 1));
      const failed = SmartBetOrigin(
        SmartBetSource.fallback,
        issue: SmartBetIssue.network,
      );
      await store.add(failed, at: before);
      await Future.wait([
        for (var i = 0; i < 11; i++) store.add(failed, at: window),
      ]);
      await store.add(local.origin, at: window);
      await store.add(SmartBetOrigin.unknown, at: window);
      final rows = await store.read(at: window);
      expect(rows.length, 2);
      expect(SmartBetOriginReport(rows, [], window).fallback, 11);
      final later = window.add(const Duration(days: 30));
      expect((await store.read(at: later)).single.count, 11);
      expect(await store.read(at: later.add(const Duration(days: 1))), isEmpty);
      await SmartBetAnalysisHistoryStore().clear();
      expect(await store.read(at: window), isEmpty);
    },
  );
}
