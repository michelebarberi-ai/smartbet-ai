import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_verified_goal_timeline.dart';

void main() {
  final kickoff = DateTime.utc(2026, 12, 1, 20);
  Map<String, dynamic> goal(int team, int minute, {int? extra,
      String detail = 'Normal Goal'}) => {
    'type': 'Goal', 'detail': detail,
    'team': {'id': team},
    'time': {'elapsed': minute, 'extra': extra},
  };
  Map<String, dynamic> fixture(List<dynamic> events, {
    int htHome = 1, int htAway = 0,
    int ftHome = 1, int ftAway = 2,
    String status = 'FT',
  }) => {
    'fixture': {'id': 42, 'date': kickoff.toIso8601String(),
      'status': {'short': status}},
    'teams': {'home': {'id': 10}, 'away': {'id': 20}},
    'score': {'halftime': {'home': htHome, 'away': htAway},
      'fulltime': {'home': ftHome, 'away': ftAway}},
    'events': events,
  };
  GoalVdLineVerifiedGoalTimeline? parse(Map<String, dynamic> data) =>
      GoalVdLineVerifiedGoalTimeline.fromFixture(data,
        expectedFixtureId: 42, expectedKickoff: kickoff);

  test('B82 timeline reconciles goals, stoppage time and periods', () {
    final t = parse(fixture([
      goal(20, 90, extra: 4, detail: 'Penalty'),
      goal(10, 45, extra: 5),
      goal(20, 60),
      goal(10, 12, detail: 'Missed Penalty'),
    ]))!;
    expect(t.evaluate('PRIMO GOL FT CASA'), isTrue);
    expect(t.evaluate('PRIMO GOL 1T CASA'), isTrue);
    expect(t.evaluate('PRIMO GOL 2T OSPITE'), isTrue);
    expect(t.evaluate('PRIMO GOL 2T CASA'), isFalse);
    expect(t.evaluate('MINUTO PRIMO GOL PARTITA 31-HT'), isTrue);
    expect(t.evaluate('MINUTO PRIMO GOL OSPITE 46-60'), isTrue);
    expect(t.evaluate('MINUTO PRIMO GOL CASA 46-60'), isFalse);
    expect(t.evaluate('HTFT 1/2'), isNull);
  });

  test('B82 scoreless match has no first scorer', () {
    final t = parse(fixture([], htHome: 0, htAway: 0,
        ftHome: 0, ftAway: 0))!;
    expect(t.evaluate('PRIMO GOL FT NESSUNO'), isTrue);
    expect(t.evaluate('PRIMO GOL 1T NESSUNO'), isTrue);
    expect(t.evaluate('PRIMO GOL 2T NESSUNO'), isTrue);
    expect(t.evaluate('MINUTO PRIMO GOL CASA NESSUNO'), isTrue);
    expect(t.evaluate('MINUTO PRIMO GOL PARTITA 0-15'), isFalse);
  });

  test('B82 refuses missing or inconsistent chronology and extra time', () {
    expect(parse(fixture([goal(10, 20), goal(20, 60)])), isNull);
    expect(parse(fixture([goal(10, 50), goal(20, 60), goal(20, 80)])), isNull);
    expect(parse(fixture([goal(10, 20), goal(20, 60), goal(20, 60)])), isNull);
    expect(parse(fixture([goal(10, 20), goal(20, 60), goal(20, 80)],
        status: 'AET')), isNull);
    expect(parse(fixture([goal(10, 20), goal(20, 60), goal(20, 80)])
        ..remove('events')), isNull);
    expect(parse(fixture([goal(10, 20), goal(20, 60), goal(20, 80)])
        ..['fixture']['id'] = 999), isNull);
  });

  test('B82 ambiguous own goals, cancellations and team identifiers stay N/D', () {
    expect(parse(fixture([goal(10, 20, detail: 'Own Goal'),
        goal(20, 60), goal(20, 80)])), isNull);
    expect(parse(fixture([goal(10, 20), goal(20, 60), goal(20, 80),
        {'type': 'Var', 'detail': 'Goal cancelled'}])), isNull);
    expect(parse(fixture([goal(999, 20), goal(20, 60), goal(20, 80)])), isNull);
  });
}
