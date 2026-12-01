import 'goalvdline_extra_goal_catalog.dart';
import 'goalvdline_extra_market_result_service.dart';

class _ObservedGoal {
  final int teamId;
  final int minute;
  final int extra;
  final String detail;
  const _ObservedGoal(this.teamId, this.minute, this.extra, this.detail);
  bool get firstHalf => minute <= 45;
}

/// Verified *observed* goals, never a forecasting model. Accept only a
/// finished regulation-time fixture with explicit event coverage and
/// a timeline that reconciles with both team scores at HT and FT.
/// API-Football documents Goal / Normal Goal, Penalty, Own Goal,
/// Missed Penalty and VAR events. Ambiguous credit/order stays N/D.
class GoalVdLineVerifiedGoalTimeline {
  final int fixtureId;
  final int homeId;
  final int awayId;
  final DateTime kickoff;
  final List<_ObservedGoal> _goals;

  GoalVdLineVerifiedGoalTimeline._(
      this.fixtureId, this.homeId, this.awayId, this.kickoff,
      List<_ObservedGoal> goals)
      : _goals = List.unmodifiable(goals);

  static GoalVdLineVerifiedGoalTimeline? fromFixture(
    Map<String, dynamic> payload, {
    required int expectedFixtureId,
    required DateTime expectedKickoff,
  }) {
    final fixture = payload['fixture'];
    final teams = payload['teams'];
    final events = payload['events'];
    if (fixture is! Map || teams is! Map || events is! List ||
        expectedFixtureId <= 0 ||
        fixture['id'] != expectedFixtureId ||
        fixture['status'] is! Map ||
        fixture['status']['short'] != 'FT') return null;
    final kickoff = DateTime.tryParse(fixture['date']?.toString() ?? '');
    if (kickoff == null || kickoff.toUtc() != expectedKickoff.toUtc()) {
      return null;
    }
    final home = teams['home'], away = teams['away'];
    if (home is! Map || away is! Map) return null;
    final h = home['id'], a = away['id'];
    if (h is! int || a is! int || h <= 0 || a <= 0 || h == a) return null;
    final score = const GoalVdLineExtraMarketResultService().fromApiFixture(payload);
    if (score == null || score.homeAtHalfTime == null ||
        score.awayAtHalfTime == null ||
        score.homeAtFullTime == null || score.awayAtFullTime == null) return null;
    final goals = <_ObservedGoal>[];
    final seen = <String>{};
    for (final item in events) {
      if (item is! Map || item['type'] is! String) return null;
      final type = (item['type'] as String).trim().toLowerCase();
      final detail = item['detail']?.toString().trim().toLowerCase() ?? '';
      if (type == 'var') {
        // Do not infer whether a cancelled goal also appears in the feed.
        if (detail != 'penalty confirmed') return null;
        continue;
      }
      if (type != 'goal') {
        if (type != 'card' && type != 'subst') return null;
        continue;
      }
      if (detail == 'missed penalty') continue;
      // Own-goal team attribution needs explicit provider verification.
      if (detail != 'normal goal' && detail != 'penalty') return null;
      final team = item['team'], time = item['time'];
      if (team is! Map || time is! Map) return null;
      final id = team['id'], minute = time['elapsed'];
      final rawExtra = time['extra'];
      if (id is! int || (id != h && id != a) ||
          minute is! int || minute < 1 || minute > 90 ||
          (rawExtra != null && rawExtra is! int)) return null;
      final extra = rawExtra as int? ?? 0;
      if (extra < 0 || extra > 30 ||
          (extra > 0 && minute != 45 && minute != 90)) return null;
      // Same clock value is ambiguous: don't guess ordering or duplicates.
      if (!seen.add('$minute:$extra')) return null;
      goals.add(_ObservedGoal(id, minute, extra, detail));
    }
    int count(int team, {bool firstHalf = false}) => goals
        .where((g) => g.teamId == team && (!firstHalf || g.firstHalf)).length;
    if (count(h) != score.homeAtFullTime ||
        count(a) != score.awayAtFullTime ||
        count(h, firstHalf: true) != score.homeAtHalfTime ||
        count(a, firstHalf: true) != score.awayAtHalfTime) return null;
    goals.sort((x, y) => x.minute == y.minute
        ? x.extra.compareTo(y.extra) : x.minute.compareTo(y.minute));
    return GoalVdLineVerifiedGoalTimeline._(expectedFixtureId, h, a,
        kickoff.toUtc(), goals);
  }

  static bool requiresTimeline(String market) {
    final name = market.trim().toUpperCase();
    return GoalVdLineExtraGoalCatalog.specialGoals.contains(name) &&
        (name.startsWith('PRIMO GOL ') || name.startsWith('MINUTO PRIMO GOL '));
  }

  /// Minimal local evidence: only fixture, teams, clock and counted goals.
  /// No player names or complete upstream payload. Re-parse on read.
  Map<String, dynamic> toSnapshot() {
    int count(int team, {bool firstHalf = false}) => _goals
        .where((g) => g.teamId == team && (!firstHalf || g.firstHalf)).length;
    return {
      'fixture': {'id': fixtureId, 'date': kickoff.toIso8601String(),
        'status': {'short': 'FT'}},
      'teams': {'home': {'id': homeId}, 'away': {'id': awayId}},
      'score': {
        'halftime': {'home': count(homeId, firstHalf: true),
          'away': count(awayId, firstHalf: true)},
        'fulltime': {'home': count(homeId), 'away': count(awayId)},
      },
      'events': [
        for (final g in _goals)
          {'type': 'Goal', 'detail': g.detail,
            'team': {'id': g.teamId},
            'time': {'elapsed': g.minute, 'extra': g.extra}},
      ],
    };
  }

  bool matchesScore({
    required int homeFt, required int awayFt,
    required int? homeHt, required int? awayHt,
  }) {
    int count(int team, {bool firstHalf = false}) => _goals
        .where((g) => g.teamId == team && (!firstHalf || g.firstHalf)).length;
    return count(homeId) == homeFt && count(awayId) == awayFt &&
        count(homeId, firstHalf: true) == homeHt &&
        count(awayId, firstHalf: true) == awayHt;
  }

  /// null = unsupported; no probability or recommendation is returned.
  bool? evaluate(String market) {
    final name = market.trim().toUpperCase();
    if (!GoalVdLineExtraGoalCatalog.specialGoals.contains(name)) return null;
    final parts = name.split(' ');
    if (name.startsWith('PRIMO GOL ')) {
      final period = parts[2], outcome = parts[3];
      final goals = _goals.where((g) =>
          period == 'FT' || (period == '1T' && g.firstHalf) ||
          (period == '2T' && !g.firstHalf));
      if (goals.isEmpty) return outcome == 'NESSUNO';
      return outcome == (goals.first.teamId == homeId ? 'CASA' : 'OSPITE');
    }
    if (name.startsWith('MINUTO PRIMO GOL ')) {
      final scope = parts[3], bucket = parts[4];
      final goals = _goals.where((g) => scope == 'PARTITA' ||
          (scope == 'CASA' && g.teamId == homeId) ||
          (scope == 'OSPITE' && g.teamId == awayId));
      if (goals.isEmpty) return bucket == 'NESSUNO';
      final minute = goals.first.minute;
      final actual = minute <= 15 ? '0-15'
          : minute <= 30 ? '16-30'
          : minute <= 45 ? '31-HT'
          : minute <= 60 ? '46-60'
          : minute <= 75 ? '61-75' : '76-FT';
      return actual == bucket;
    }
    return null;
  }
}
