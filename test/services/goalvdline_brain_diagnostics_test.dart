import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../lib/ai/confidence_engine.dart';
import '../../lib/ai/risk_engine.dart';
import '../../lib/ai/value_engine.dart';
import '../../lib/ai/explanation_engine.dart';
import '../../lib/services/goalvdline_brain_diagnostics.dart';
import '../../lib/services/goalvdline_brain_memory.dart';
import '../../lib/services/goalvdline_individual_learning.dart';
import '../../lib/services/smartbet_analysis_history_store.dart';

final now = DateTime.utc(2025, 6, 1);
final kickoff = now.add(const Duration(hours: 2));
final freeze = now.subtract(const Duration(days: 100));
const engine = SmartBetAnalysisEngine.smartBet;
BrainForecast forecast({double p = .8, SmartBetAnalysisEngine owner = engine,
  int fixture = 1, String market = '1'}) =>
  BrainForecast(engine: owner, fixtureId: fixture, modelVersion: 'v1',
    parameterVersion: 'p1', market: market, country: 'Italy', league: 'Serie A',
    kickoff: kickoff, recordedAt: now, inputsKnownAt: now, probability: p);
BrainLearningReport history({String version = 'v1', DateTime? evaluated}) =>
  BrainLearningReport(engine: engine, modelVersion: version,
    parameterVersion: 'p1', country: 'Italy', league: 'Serie A', market: '1',
    trainingCutoff: freeze, evaluatedAt: evaluated ?? now,
    trainingSamples: 100, trainingDays: 30, validationSamples: 100,
    validationDays: 30, baselineBrier: .19, baselineLogLoss: .56,
    status: BrainLearningStatus.rejected);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('confidence uses observed baseline evidence and rejects wrong version or future', () {
    final f = forecast();
    expect(ConfidenceEngine.assess(f, asOf: now).status, EvidenceStatus.insufficient);
    final e = ConfidenceEngine.assess(f, asOf: now, history: history());
    expect(e.status, EvidenceStatus.measured);
    expect(e.brier, .19);
    expect(ConfidenceEngine.assess(f, asOf: now, history: history(version: 'v0')).status,
      EvidenceStatus.incompatible);
    expect(ConfidenceEngine.assess(f, asOf: now, history: history(
      evaluated: now.add(const Duration(seconds: 1)))).status,
      EvidenceStatus.incompatible);
  });
  test('risk distinguishes complement, evidence and disagreement', () {
    final f = forecast();
    final e = ConfidenceEngine.assess(f, asOf: now);
    final r = const RiskEngine().assess(f, e, asOf: now, comparison: [
      forecast(p: .55, owner: SmartBetAnalysisEngine.diego),
      forecast(p: .1, owner: SmartBetAnalysisEngine.simulator, fixture: 2),
    ]);
    expect(r.nonOccurrenceProbability, closeTo(.2, 1e-12));
    expect(r.disagreement, closeTo(.25, 1e-12));
    expect(r.flags, containsAll([ForecastRiskFlag.divergence,
      ForecastRiskFlag.missingValidation, ForecastRiskFlag.incompleteComparison]));
    expect(r.requiresReview, isTrue);
    final notes = const ExplanationEngine().explain(f, e, r);
    expect(notes.any((n) => n.contains('insufficiente')), isTrue);
    expect(notes.any((n) => n.contains('Divergenza elevata')), isTrue);
  });
  test('price arithmetic isolated, no live authorization', () {
    final v = const ValueEngine().compare(sportingProbability: .6, decimalOdd: 2)!;
    expect(v.breakEvenProbability, .5);
    expect(v.theoreticalNetPerUnit, closeTo(.2, 1e-12));
    expect(v.allowedForLiveSelection, isFalse);
    expect(const ValueEngine().compare(sportingProbability: double.nan,
      decimalOdd: 2), isNull);
    expect(const ValueEngine().compare(sportingProbability: .6,
      decimalOdd: 1), isNull);
  });
  test('diagnostics read actual ledger and do not invent metrics', () async {
    SharedPreferences.setMockInitialValues({});
    final f = forecast();
    final report = await const GoalVdLineBrainDiagnostics().review(f,
      trainingCutoff: freeze, asOf: now);
    expect(report.forecast, same(f));
    expect(report.evidence.status, EvidenceStatus.insufficient);
    expect(report.evidence.sampleSize, 0);
    expect(report.evidence.brier, isNull);
    expect(report.risk.disagreement, isNull);
    expect(report.allowedForLiveSelection, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(BrainMemoryStore.storageKey), isFalse);
  });
}
