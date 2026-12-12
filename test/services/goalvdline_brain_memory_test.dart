import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../lib/services/goalvdline_brain_memory.dart';
import '../../lib/services/smartbet_analysis_history_store.dart';

final kickoff = DateTime.utc(2025, 1, 2, 15);
final before = kickoff.subtract(const Duration(hours: 1));
final after = kickoff.add(const Duration(hours: 3));

BrainForecast forecast(SmartBetAnalysisEngine engine, {
  String version = 'v1', String parameters = 'p1', double p = .8,
  String market = '1', DateTime? inputsKnownAt,
}) => BrainForecast(engine: engine, fixtureId: 7, modelVersion: version,
  parameterVersion: parameters, market: market, country: 'Italy',
  league: 'Serie A', kickoff: kickoff, recordedAt: before,
  inputsKnownAt: inputsKnownAt ?? before, probability: p);

BrainOutcome outcome({int home = 1, int away = 0}) => BrainOutcome(
  fixtureId: 7, homeGoals: home, awayGoals: away, kickoff: kickoff,
  knownAt: after, source: 'test-fixture');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = BrainMemoryStore.instance;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<BrainExperience>> read(SmartBetAnalysisEngine engine, {
    String version = 'v1', String parameters = 'p1', DateTime? cutoff,
  }) => store.experiences(engine: engine, modelVersion: version,
    parameterVersion: parameters,
    asOf: cutoff ?? after.add(const Duration(seconds: 1)));

  test('each engine and parameter version has separate immutable memory', () async {
    for (final engine in SmartBetAnalysisEngine.values) {
      expect(await store.capture(forecast(engine), observedAt: before), isTrue);
    }
    expect(await store.capture(forecast(SmartBetAnalysisEngine.smartBet, p: .1),
      observedAt: before), isFalse);
    expect(await store.capture(forecast(SmartBetAnalysisEngine.smartBet,
      parameters: 'p2', p: .4), observedAt: before), isTrue);
    expect(await store.settle(outcome(), observedAt: after), isTrue);
    for (final engine in SmartBetAnalysisEngine.values) {
      final row = (await read(engine)).single;
      expect(row.forecast.engine, engine);
      expect(row.forecast.probability, .8);
      expect(row.brier, closeTo(.04, 1e-10));
    }
    expect((await read(SmartBetAnalysisEngine.smartBet,
      parameters: 'p2')).single.forecast.probability, .4);
    expect(await read(SmartBetAnalysisEngine.smartBet, version: 'v2'), isEmpty);
  });

  test('one engine can learn from a resolved fixture without other engines', () async {
    await store.capture(forecast(SmartBetAnalysisEngine.diego), observedAt: before);
    expect(await store.settle(outcome(home: 0, away: 1), observedAt: after), isTrue);
    expect(await read(SmartBetAnalysisEngine.smartBet), isEmpty);
    expect(await read(SmartBetAnalysisEngine.diego, cutoff: after), isEmpty);
    final row = (await read(SmartBetAnalysisEngine.diego)).single;
    expect(row.occurred, isFalse);
    expect(row.residual, -.8);
    expect(row.brier, closeTo(.64, 1e-10));
  });

  test('rejects future data, retrospective capture and non-binary market', () async {
    expect(() => forecast(SmartBetAnalysisEngine.simulator,
      inputsKnownAt: kickoff), throwsArgumentError);
    expect(() => forecast(SmartBetAnalysisEngine.simulator,
      market: 'OVER 2.0'), throwsArgumentError);
    await expectLater(store.capture(forecast(SmartBetAnalysisEngine.simulator),
      observedAt: kickoff), throwsArgumentError);
    await expectLater(store.settle(outcome(), observedAt: before), throwsArgumentError);
  });

  test('conflicting final scores quarantine a fixture across all versions', () async {
    await store.capture(forecast(SmartBetAnalysisEngine.metaAi), observedAt: before);
    await store.settle(outcome(), observedAt: after);
    expect((await read(SmartBetAnalysisEngine.metaAi)).length, 1);
    expect(await store.settle(outcome(home: 0, away: 2), observedAt: after), isFalse);
    expect(await read(SmartBetAnalysisEngine.metaAi), isEmpty);
  });
}
