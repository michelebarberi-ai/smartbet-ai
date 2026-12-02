import 'dart:convert';

import 'goalvdline_event_study_store.dart';
import 'goalvdline_extra_goal_catalog.dart';
import 'goalvdline_extra_markets_service.dart';
import 'goalvdline_verified_goal_timeline.dart';

/// Descriptive, experimental forecast from strictly past verified timelines.
/// Estimate mutually exclusive categorical outcomes together. Never infer
/// a goal's minute or team from the final score, or claim calibration.
class GoalVdLineEventForecastService {
  const GoalVdLineEventForecastService();

  List<GoalVdLineExtraMarketEstimate> estimate({
    required Iterable<GoalVdLineEventSample> samples,
    required int leagueId, required int fixtureId,
    required int homeId, required int awayId,
    required DateTime asOf, required Iterable<String> markets,
  }) {
    final unique = <int, GoalVdLineEventSample>{};
    final conflicts = <int>{};
    for (final s in samples) {
      final id = s.timeline.fixtureId;
      if (!s.valid || s.leagueId != leagueId || id == fixtureId ||
          !s.verifiedAt.isBefore(asOf)) continue;
      final old = unique[id];
      if (old != null && jsonEncode(old.timeline.toSnapshot()) !=
          jsonEncode(s.timeline.toSnapshot())) conflicts.add(id);
      unique.putIfAbsent(id, () => s);
    }
    for (final id in conflicts) { unique.remove(id); }
    final league = unique.values.toList();
    String day(GoalVdLineEventSample s) =>
        s.timeline.kickoff.toUtc().toIso8601String().substring(0, 10);
    final days = league.map(day).toSet().length;
    final enough = leagueId > 0 && league.length >= 100 && days >= 14;
    final home = league.where((s) => homeId > 0 && s.timeline.homeId == homeId).toList();
    final away = league.where((s) => awayId > 0 && s.timeline.awayId == awayId).toList();
    final homeEnough = home.length >= 10 && home.map(day).toSet().length >= 7;
    final awayEnough = away.length >= 10 && away.map(day).toSet().length >= 7;

    return [
      for (final market in markets.where(GoalVdLineVerifiedGoalTimeline.requiresTimeline))
        if (!enough)
          GoalVdLineExtraMarketEstimate(market: market, probabilityPercent: null,
            experimental: true,
            evidence: 'Cronologie verificate: ${league.length}/100 partite, $days/14 giornate')
        else
          _estimate(market, league, homeEnough ? home : const [],
            awayEnough ? away : const [], days),
    ];
  }

  GoalVdLineExtraMarketEstimate _estimate(String market,
      List<GoalVdLineEventSample> league, List<GoalVdLineEventSample> home,
      List<GoalVdLineEventSample> away, int days) {
    final prefix = market.substring(0, market.lastIndexOf(' ') + 1);
    final outcomes = GoalVdLineExtraGoalCatalog.specialGoals
        .where((m) => m.startsWith(prefix)).length;
    int hits(List<GoalVdLineEventSample> rows) =>
        rows.where((s) => s.timeline.evaluate(market) == true).length;
    // Symmetric pseudo-counts ensure a coherent categorical distribution.
    final prior = (hits(league) + 1) / (league.length + outcomes);
    final h = (hits(home) + 30 * prior) / (home.length + 30);
    final a = (hits(away) + 30 * prior) / (away.length + 30);
    // Fixed equal role budgets, fallback to league for missing team history.
    final p = (0.50 * prior + 0.25 * h + 0.25 * a) * 100;
    return GoalVdLineExtraMarketEstimate(
      market: market, probabilityPercent: p, experimental: true,
      evidence: 'Cronologie pre-match: ${league.length} partite/$days giornate; '
          'casa ${home.length}, ospite ${away.length}; stima non calibrata',
    );
  }
}
