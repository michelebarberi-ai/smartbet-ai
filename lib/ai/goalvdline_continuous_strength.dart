import 'dart:math' as math;

import '../models/match_model.dart';
import '../services/goalvdline_score_distribution.dart';
import '../services/team_form_service.dart';

/// Prospective local experiment. No quote, official forecast or result input.
/// Store its first three-way vector and sample sizes, not the team histories.
class GoalVdLineContinuousStrength {
  final int homeMatches, awayMatches;
  final List<double> signs;

  GoalVdLineContinuousStrength._(
    this.homeMatches,
    this.awayMatches,
    List<double> p,
  ) : signs = List.unmodifiable(p) {
    if (homeMatches < 3 ||
        awayMatches < 3 ||
        p.length != 3 ||
        p.any((v) => !v.isFinite || v < 0 || v > 1) ||
        (p.reduce((a, b) => a + b) - 1).abs() > 1e-8) {
      throw const FormatException('Invalid continuous strength observation');
    }
  }

  Map<String, dynamic> toJson() => {
    'homeN': homeMatches,
    'awayN': awayMatches,
    'p': signs,
  };
  factory GoalVdLineContinuousStrength.fromJson(Map<String, dynamic> json) =>
      GoalVdLineContinuousStrength._(
        json['homeN'] as int,
        json['awayN'] as int,
        (json['p'] as List).map((v) => (v as num).toDouble()).toList(),
      );

  static GoalVdLineContinuousStrength? cached(
    MatchModel match,
    DateTime capturedAt,
  ) {
    final kickoff = DateTime.tryParse(match.date)?.toUtc();
    if (kickoff == null ||
        !capturedAt.isBefore(kickoff) ||
        !match.hasTeamIds ||
        match.fixtureId <= 0) {
      return null;
    }
    TeamFormData? form(int id) => TeamFormService.cachedAt(
      teamId: id,
      fixtureId: match.fixtureId,
      kickoff: kickoff,
      asOf: capturedAt,
    );
    final home = form(match.homeTeamId), away = form(match.awayTeamId);
    if (home == null || away == null) return null;
    return estimate(home, away);
  }

  static GoalVdLineContinuousStrength? estimate(
    TeamFormData home,
    TeamFormData away,
  ) {
    if (home.teamId == away.teamId) return null;
    for (final team in [home, away]) {
      if (team.teamId <= 0 ||
          team.matchesPlayed < 3 ||
          team.wins + team.draws + team.losses != team.matchesPlayed ||
          team.homeWins + team.awayWins != team.wins ||
          team.homeDraws + team.awayDraws != team.draws ||
          team.homeLosses + team.awayLosses != team.losses ||
          [
            team.goalsFor,
            team.goalsAgainst,
            team.homeWins,
            team.homeDraws,
            team.homeLosses,
            team.awayWins,
            team.awayDraws,
            team.awayLosses,
          ].any((n) => n < 0)) {
        return null;
      }
    }

    // Fixed research priors. Pool sparse attack/defence rates towards
    // 1.30 and venue form towards the team's own smoothed points rate.
    double goals(int n, int matches) => (n + 5 * 1.30) / (matches + 5);
    double form(TeamFormData t, bool atHome) {
      final all =
          (3 * t.wins + t.draws + 5 * 1.35) / (3 * (t.matchesPlayed + 5));
      final w = atHome ? t.homeWins : t.awayWins;
      final d = atHome ? t.homeDraws : t.awayDraws;
      final l = atHome ? t.homeLosses : t.awayLosses;
      final venue = (3 * w + d + 5 * 3 * all) / (3 * (w + d + l + 5));
      return .65 * all + .35 * venue;
    }

    final h = home.matchesPlayed, a = away.matchesPlayed;
    final shift = math.exp(.35 * (form(home, true) - form(away, false)));
    final attackH =
        .55 * goals(home.goalsFor, h) + .45 * goals(away.goalsAgainst, a);
    final attackA =
        .55 * goals(away.goalsFor, a) + .45 * goals(home.goalsAgainst, h);
    final prior = GoalVdLineScoreDistribution.resultPrior(
      (1.06 * attackH * shift).clamp(.05, 8.0),
      (.96 * attackA / shift).clamp(.05, 8.0),
    );
    // The pair of forms can share fixtures, so give the draw count a
    // deliberately small weight. Redistribute only the non-draw mass.
    final draw = (60 * prior[1] + home.draws + away.draws) / (60 + h + a);
    final decisive = prior[0] + prior[2];
    return GoalVdLineContinuousStrength._(h, a, [
      (1 - draw) * prior[0] / decisive,
      draw,
      (1 - draw) * prior[2] / decisive,
    ]);
  }
}
