import 'package:flutter_test/flutter_test.dart';
import '../../lib/services/goalvdline_meta_candidate.dart';
import '../../lib/services/goalvdline_brain_memory.dart';
import '../../lib/services/smartbet_analysis_history_store.dart';

const engines = GoalVdLineMetaCandidate.engines;
final start = DateTime.utc(2025, 1, 1);
final target = start.add(const Duration(days: 150));
final cutoff = target.subtract(const Duration(hours: 2));

BrainForecast forecast(SmartBetAnalysisEngine engine, int id, double p, {
  String version = 'v1', String market = '1',
}) {
  final kickoff = start.add(Duration(days: id));
  final recorded = kickoff.subtract(const Duration(hours: 3));
  return BrainForecast(engine: engine, fixtureId: id + 1, modelVersion: version,
    parameterVersion: 'p1', market: market, country: 'Italy', league: 'Serie A',
    kickoff: kickoff, recordedAt: recorded, inputsKnownAt: recorded,
    probability: p);
}

List<BrainForecast> current({double a = .55, double b = .60, double c = .58}) =>
  [forecast(engines[0], 150, a), forecast(engines[1], 150, b),
   forecast(engines[2], 150, c)];

List<BrainExperience> history({int count = 100, bool shared = true}) => [
  for (var i = 0; i < count; i++)
    for (var j = 0; j < engines.length; j++)
      experience(i, j, shared: shared),
];

BrainExperience experience(int i, int j, {bool shared = true,
  String version = 'v1', bool late = false}) {
  final hit = i.isEven;
  final y = hit ? 1.0 : 0.0;
  final residual = shared && j < 2 ? (hit ? .2 : -.2) :
    (i % (j + 3) == 0 ? (hit ? .8 : -.8) : 0.0);
  final f = forecast(engines[j], i, y - residual, version: version);
  final o = BrainOutcome(fixtureId: f.fixtureId, homeGoals: hit ? 1 : 0,
    awayGoals: 0, kickoff: f.kickoff, source: 'synthetic',
    knownAt: late ? cutoff : f.kickoff.add(const Duration(hours: 3)));
  return BrainExperience(f, o, hit);
}

MetaJudgment judge(List<BrainExperience> h, {List<BrainForecast>? now,
  bool autonomous = true}) => const GoalVdLineMetaCandidate().evaluate(
    forecasts: now ?? current(), history: h, asOf: cutoff,
    autonomousSimulator: autonomous);

void main() {
  test('needs three matched sources and autonomous simulator provenance', () {
    expect(judge([], autonomous: false).status, MetaReviewStatus.insufficientSources);
    expect(judge([], now: current().take(2).toList()).exploratoryProbability, isNull);
    expect(judge([], now: [current()[0], current()[0], current()[2]]).status,
      MetaReviewStatus.insufficientSources);
    final r = judge([]);
    expect(r.status, MetaReviewStatus.insufficientHistory);
    expect(r.abstains, isTrue);
    expect(r.allowedForLiveSelection, isFalse);
  });
  test('paired errors identify shared bias and weights remain bounded', () {
    final r = judge(history());
    expect(r.pairedFixtures, 100);
    expect(r.distinctDays, 100);
    expect(r.residualCorrelations['smartBet|diego'], closeTo(1, 1e-12));
    expect(r.status, MetaReviewStatus.correlated);
    expect(r.abstains, isTrue);
    expect(r.weights.values.fold<double>(0, (s, v) => s + v), closeTo(1, 1e-12));
    expect(r.weights.values.every((w) => w >= 1/6 && w <= 2/3), isTrue);
  });
  test('no future, version-mismatched or conflicting results in learning', () {
    final h = history();
    h.removeAt(0);
    h.add(experience(0, 0, version: 'v0'));
    h.removeWhere((e) => e.forecast.fixtureId == 2 &&
      e.forecast.engine == engines[1]);
    h.add(experience(1, 1, late: true));
    final r = judge(h);
    expect(r.pairedFixtures, 98);
    expect(r.historicalBrier, isEmpty);
    expect(r.status, MetaReviewStatus.insufficientHistory);
  });
  test('large disagreement overrides agreement of majority and evidence', () {
    final r = judge(history(), now: current(a: .65, b: .65, c: .45));
    expect(r.status, MetaReviewStatus.divergent);
    expect(r.abstains, isTrue);
    expect(r.allowedForLiveSelection, isFalse);
  });
  test('sufficient varied error history yields research only', () {
    final r = judge(history(shared: false));
    expect(r.status, MetaReviewStatus.research);
    expect(r.pairedFixtures, 100);
    expect(r.historicalBrier.length, 3);
    expect(r.allowedForLiveSelection, isFalse);
  });
}
