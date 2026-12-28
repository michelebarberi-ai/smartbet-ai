import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/ai/goalvdline_match_engine.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/models/goalvdline_match_engine_models.dart';
import 'package:smartbet_ai_new/services/diego_ai_market_probability_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_fourth_brain_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_score_distribution.dart';
import 'package:smartbet_ai_new/services/smartbet_market_probability_service.dart';

AnalysisResult _smart({
  double home = 2.2,
  int goal = 55,
  int over15 = 78,
  int over25 = 55,
}) => AnalysisResult(
  smartScore: 75,
  homeProbability: 25,
  drawProbability: 23,
  awayProbability: 52,
  over15Probability: over15,
  under15Probability: 100 - over15,
  over25Probability: over25,
  under25Probability: 100 - over25,
  goalProbability: goal,
  noGoalProbability: 100 - goal,
  expectedHomeGoals: home,
  expectedAwayGoals: 1.0,
  prediction: '2',
  valueBet: '',
  risk: '',
  explanation: '',
);

GoalVdLineTeamState _team(int id) => GoalVdLineTeamState(
  teamId: id,
  teamName: 'Team $id',
  structuralStrength: 60,
  squadStrength: 70,
  attackStrength: 65,
  defenseStrength: 61,
  recentFormStrength: 67,
  venueStrength: 59,
  motivationStrength: 63,
  availabilityStrength: 60,
  goalsForPerMatch: 1.5,
  goalsAgainstPerMatch: 1.1,
  recentGoalsForPerMatch: 1.7,
  recentGoalsAgainstPerMatch: 1.3,
  injuredPlayers: 0,
  suspendedPlayers: 0,
  unavailablePlayers: 0,
  contextAdjustment: 0,
  lineupAvailable: true,
  dataConfidence: 75,
);

void main() {
  test('SmartBet fits marginals and respects AND, OR and zero-goal bounds', () {
    final a = _smart();
    final scores = GoalVdLineScoreDistribution.fit(a);
    double sum(bool Function(int, int) accept) => scores
        .where((s) => accept(s.home, s.away))
        .fold(0.0, (p, s) => p + s.probability);
    expect(sum((h, v) => true), closeTo(1, 1e-8));
    expect(sum((h, v) => h > v), closeTo(.25, 1e-8));
    expect(sum((h, v) => h == v), closeTo(.23, 1e-8));
    expect(sum((h, v) => h + v >= 2), closeTo(.78, 1e-8));
    expect(sum((h, v) => h + v >= 3), closeTo(.55, 1e-8));
    expect(sum((h, v) => h * v > 0), closeTo(.55, 1e-8));
    int p(String k) => SmartBetMarketProbabilityService.estimateFor(a, k)!;
    expect(p('1 + O1.5'), lessThanOrEqualTo(25));
    expect(p('1X + O1.5'), lessThanOrEqualTo(48));
    expect(p('GOAL O OVER 1.5'), 78);
    expect(p('1 O OVER 1.5') + p('1 + O1.5'), closeTo(103, 1));
    expect(p('OVER 3.5') + p('UNDER 3.5'), 100);
    expect(p('CASA SEGNA PRIMA'), lessThanOrEqualTo(p('CASA SEGNA')));
  });
  test(
    'Contradictions and invalid inputs never become zero-valued predictions',
    () {
      for (final a in [
        _smart(home: 0),
        _smart(home: double.nan),
        _smart(goal: 90),
        _smart(goal: 0), // even 0-0 cannot supply all draws with U1.5 below X
        _smart(over25: 95),
      ]) {
        expect(
          SmartBetMarketProbabilityService.estimateFor(a, '1 + O1.5'),
          isNull,
        );
        expect(
          GoalVdLineFourthBrainService.smartBetComparisonMarkets(
            a,
          ).containsKey('1 + O1.5'),
          isFalse,
        );
      }
      expect(
        SmartBetMarketProbabilityService.estimateFor(
          _smart(goal: 0, over15: 65),
          'GOAL + O2.5',
        ),
        0,
      );
    },
  );
  test(
    'Equal pooling varies inside one legacy bucket and keeps 100 points',
    () {
      List<int> mix(double home) => GoalVdLineScoreDistribution.pooledResult(
        strength: [38, 30, 32],
        home: home,
        away: 1.15,
      );
      for (final h in [.15, .3, 1.3, 1.9, 3.8, 12.0]) {
        expect(mix(h).reduce((a, b) => a + b), 100);
      }
      expect(mix(1.9).first, greaterThan(mix(1.3).first));
      expect(mix(0), [38, 30, 32]);
    },
  );
  test(
    'Diego settles derived markets on every Monte Carlo score, not the top five',
    () {
      final result = GoalVdLineMatchEngine.simulate(
        GoalVdLineMatchEngineInput(
          fixtureId: 19,
          home: _team(1),
          away: _team(2),
          simulations: 4000,
          competitionWeight: 1,
        ),
      );
      expect(result.exactScores, hasLength(5));
      expect(result.scoreDistribution.length, greaterThan(5));
      final p = {
        for (final m in const DiegoAiMarketProbabilityService().build(result))
          m.market: m.probability,
      };
      double mass(bool Function(int, int) accepts) => result.scoreDistribution
          .where((s) => accepts(s.homeGoals, s.awayGoals))
          .fold(0.0, (v, s) => v + s.probability);
      expect(mass((h, a) => true), closeTo(1, 1e-10));
      expect(p['UNDER 4.5'], closeTo(mass((h, a) => h + a <= 4), 1e-10));
      expect(p['CASA 2+ GOL'], closeTo(mass((h, a) => h >= 2), 1e-10));
      expect(
        p['GOAL + O2.5'],
        closeTo(mass((h, a) => h * a > 0 && h + a > 2), 1e-10),
      );
      expect(
        p['CASA SEGNA PRIMA']! + p['OSPITE SEGNA PRIMA']!,
        closeTo(mass((h, a) => h + a > 0), 1e-10),
      );
      expect(p['OSPITE SEGNA PRIMA'], lessThanOrEqualTo(p['OSPITE SEGNA']!));
    },
  );
  test(
    'Meta shares one family and skips an incomplete dependent simulator',
    () {
      final report = const GoalVdLineFourthBrainService().evaluate(
        fixtureId: 9,
        country: 'IT',
        league: 'Serie A',
        kickoffAt: DateTime.utc(2027),
        asOf: DateTime.utc(2026),
        expanded: true,
        smartBet: const {
          '1': .41,
          'X': .28,
          '2': .30,
          '1X': .62,
          'X2': .32,
          '12': .5,
        },
        diego: const {
          '1': .37,
          'X': .30,
          '2': .34,
          '1X': .66,
          'X2': .44,
          '12': .59,
        },
        simulator: const {'1': .67},
        simulatorInputSource: 'smartBet',
      );
      final p = {for (final m in report.forecasts) m.market: m.probability};
      expect(
        report.forecasts.every(
          (m) => m.simulatorWeight == 0 && !m.allowedForLiveSelection,
        ),
        isTrue,
      );
      expect(p['1']! + p['X']! + p['2']!, closeTo(1, 1e-10));
      expect(p['1X']! + p['2']!, closeTo(1, 1e-10));
      expect(p['12']! + p['X']!, closeTo(1, 1e-10));
      expect(p['X2']! + p['1']!, closeTo(1, 1e-10));
    },
  );
}
