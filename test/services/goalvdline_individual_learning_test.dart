import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../lib/services/goalvdline_brain_memory.dart';
import '../../lib/services/goalvdline_individual_learning.dart';
import '../../lib/services/smartbet_analysis_history_store.dart';

final start = DateTime.utc(2024, 1, 1);
final freeze = start.add(const Duration(days: 100));
final cutoff = start.add(const Duration(days: 202));
const engine = SmartBetAnalysisEngine.diego;
const learning = GoalVdLineIndividualLearning();

BrainExperience row(int i, {double p = .8, bool? hit,
  SmartBetAnalysisEngine owner = engine, String version = 'v1',
  DateTime? knownAt, DateTime? predictedAt}) {
  final k = start.add(Duration(days: i, hours: 12));
  final recorded = predictedAt ?? k.subtract(const Duration(hours: 2));
  final f = BrainForecast(engine: owner, fixtureId: i + 1,
    modelVersion: version, parameterVersion: 'p1', market: '1',
    country: 'Italy', league: 'Serie A', kickoff: k, recordedAt: recorded,
    inputsKnownAt: recorded, probability: p);
  final y = hit ?? i.isEven;
  final o = BrainOutcome(fixtureId: f.fixtureId, homeGoals: y ? 1 : 0,
    awayGoals: 0, kickoff: k, knownAt: knownAt ?? k.add(const Duration(hours: 3)),
    source: 'synthetic');
  return BrainExperience(f, o, y);
}

List<BrainExperience> data() => List.generate(200, row);

BrainLearningReport review(Iterable<BrainExperience> rows) =>
  learning.evaluate(rows, engine: engine, modelVersion: 'v1',
    parameterVersion: 'p1', country: 'Italy', league: 'Serie A', market: '1',
    trainingCutoff: freeze, asOf: cutoff);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('learns bounded overconfidence from own history only', () {
    final r = review(data());
    expect(r.trainingSamples, 100);
    expect(r.validationSamples, 100);
    expect(r.trainingResidual, closeTo(-.3, 1e-12));
    expect(r.candidateShift, closeTo(-.08, 1e-12));
    expect(r.status, BrainLearningStatus.eligibleForShadowTrial);
    expect(r.improvement, greaterThan(0));
    expect(r.candidateLogLoss, lessThan(r.baselineLogLoss!));
    expect(r.allowedForLiveSelection, isFalse);
  });
  test('rejects correction if improvement does not generalize', () {
    final rows = [
      for (var i = 0; i < 100; i++) row(i),
      for (var i = 100; i < 200; i++) row(i, hit: true),
    ];
    final r = review(rows);
    expect(r.status, BrainLearningStatus.rejected);
    expect(r.improvement, lessThan(0));
  });
  test('excludes duplicate, foreign, late and conflicting experiences', () {
    final rows = data();
    rows.add(row(0));
    rows.add(row(0, owner: SmartBetAnalysisEngine.smartBet, p: .1));
    rows.add(row(0, version: 'old', p: .1));
    rows[99] = row(99, knownAt: freeze);
    rows[100] = row(100, predictedAt: freeze);
    rows[199] = row(199, knownAt: cutoff);
    rows.add(row(1, hit: true));
    final r = review(rows.reversed);
    expect(r.trainingSamples, 98);
    expect(r.validationSamples, 98);
    expect(r.status, BrainLearningStatus.insufficientData);
    expect(r.candidateShift, isNull);
  });
  test('rejects instability across early and recent holdout halves', () {
    final rows = [
      for (var i = 0; i < 150; i++) row(i),
      for (var i = 150; i < 200; i++) row(i, hit: true),
    ];
    final r = review(rows);
    expect(r.earlyGain, greaterThan(0));
    expect(r.recentGain, lessThan(0));
    expect(r.status, BrainLearningStatus.rejected);
  });
  test('reads the individual persisted ledger without modifying it', () async {
    SharedPreferences.setMockInitialValues({});
    final e = row(0);
    final store = BrainMemoryStore.instance;
    await store.capture(e.forecast, observedAt: e.forecast.recordedAt);
    await store.settle(e.outcome, observedAt: e.outcome.knownAt);
    final r = await learning.reviewMemory(engine: engine, modelVersion: 'v1',
      parameterVersion: 'p1', country: 'Italy', league: 'Serie A', market: '1',
      trainingCutoff: freeze, asOf: cutoff);
    expect(r.trainingSamples, 1);
    expect(r.status, BrainLearningStatus.insufficientData);
    final saved = await store.experiences(engine: engine, modelVersion: 'v1',
      parameterVersion: 'p1', asOf: cutoff);
    expect(saved.single.forecast.probability, .8);
  });
}
