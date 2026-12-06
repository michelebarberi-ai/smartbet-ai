import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'football_api_service.dart';
import 'goalvdline_extra_market_result_service.dart';
import 'goalvdline_extra_markets_service.dart';
import 'goalvdline_rome_day_window.dart';
import 'goalvdline_verified_goal_timeline.dart';
import 'personal_coupon_store.dart';
import 'smartbet_analysis_history_store.dart';
import 'smartbet_analysis_market_settlement.dart';

enum PersonalPickReviewStatus {
  pending,
  correct,
  wrong,
  unsupported,
  disputed,
}

class PersonalPickReview {
  final PersonalPickReviewStatus status;
  final PersonalVerifiedScore? score;

  const PersonalPickReview(this.status, this.score);
}

class PersonalCouponReviewSummary {
  final int correct;
  final int wrong;
  final int pending;
  final int unsupported;
  final int disputed;

  const PersonalCouponReviewSummary({
    required this.correct,
    required this.wrong,
    required this.pending,
    required this.unsupported,
    required this.disputed,
  });

  int get verified => correct + wrong;
  int get total => verified + pending + unsupported + disputed;
}

class PersonalCouponRefreshReport {
  final Map<String, PersonalVerifiedScore> scores;
  final int daysQueried;
  final int apiErrors;
  final int fixturesEligible;
  final int fixturesNotFinal;
  final int missingKickoff;

  const PersonalCouponRefreshReport({
    required this.scores,
    required this.daysQueried,
    required this.apiErrors,
    required this.fixturesEligible,
    required this.fixturesNotFinal,
    required this.missingKickoff,
  });
}

class PersonalMarketReviewSegment {
  final String country;
  final String league;
  final String market;
  final bool editedByUser;
  final int correct;
  final int wrong;

  const PersonalMarketReviewSegment({
    required this.country, required this.league,
    required this.market, required this.editedByUser,
    required this.correct, required this.wrong,
  });

  int get sampleSize => correct + wrong;
}

/// Private, read-only match assessment. An actual final score is required.
/// Missing/unsettleable markets are NEVER classified as losing predictions.
class PersonalCouponReviewService {
  const PersonalCouponReviewService();

  static String _key(PersonalSelection pick) =>
      '${pick.fixtureId.trim()}|${pick.currentMarket.trim().toUpperCase()}';

  /// Count presence across distinct named slips, not raw occurrences.
  Map<String, int> repeatedSelections(Iterable<PersonalCoupon> coupons) {
    final result = <String, int>{};
    for (final coupon in coupons) {
      for (final key in coupon.selections.map(_key).toSet()) {
        result[key] = (result[key] ?? 0) + 1;
      }
    }
    return result;
  }

  int repeatedInCoupons(
    PersonalSelection pick, Map<String, int> counts,
  ) => counts[_key(pick)] ?? 0;

  PersonalVerifiedScore? verifiedScore(
    PersonalSelection selection,
    Iterable<SmartBetAnalysisRecord> records,
  ) {
    final home = selection.verifiedHomeGoals;
    final away = selection.verifiedAwayGoals;
    final verifiedAt = selection.scoreVerifiedAt;
    if (home != null && away != null && home >= 0 && away >= 0 &&
        verifiedAt != null) {
      return PersonalVerifiedScore(
        homeGoals: home, awayGoals: away, verifiedAt: verifiedAt,
        homeAtHalfTime: selection.verifiedHomeAtHalfTime,
        awayAtHalfTime: selection.verifiedAwayAtHalfTime,
        goalTimelineJson: selection.verifiedGoalTimelineJson,
      );
    }

    // Use only locally archived *verified* results. Do not interpret a
    // retrospective prediction or an unconfirmed score as a real outcome.
    final fixtureId = int.tryParse(selection.fixtureId);
    if (fixtureId == null || fixtureId <= 0) return null;
    final found = records.where((record) =>
        record.fixtureId == fixtureId &&
        record.actualHomeGoals != null &&
        record.actualAwayGoals != null &&
        record.actualHomeGoals! >= 0 &&
        record.actualAwayGoals! >= 0 &&
        record.outcomeKnownBy != null &&
        record.outcomeKnownBy!.isAfter(record.matchDate) &&
        record.status != SmartBetAnalysisStatus.pending).toList();

    if (found.isEmpty) return null;
    final first = found.first;
    if (found.any((r) => r.actualHomeGoals != first.actualHomeGoals ||
        r.actualAwayGoals != first.actualAwayGoals)) return null;

    return PersonalVerifiedScore(
      homeGoals: first.actualHomeGoals!,
      awayGoals: first.actualAwayGoals!,
      verifiedAt: first.outcomeKnownBy!,
    );
  }

  PersonalPickReview review(
    PersonalSelection selection,
    Iterable<SmartBetAnalysisRecord> records,
  ) {
    final id = int.tryParse(selection.fixtureId);
    final pairs = <(int,int)>{};
    final savedHome = selection.verifiedHomeGoals;
    final savedAway = selection.verifiedAwayGoals;
    if (savedHome != null && savedAway != null && savedHome >= 0 &&
        savedAway >= 0 && selection.scoreVerifiedAt != null) {
      pairs.add((savedHome,savedAway));
    }
    for (final r in records) {
      final h=r.actualHomeGoals, a=r.actualAwayGoals, known=r.outcomeKnownBy;
      if (id!=null && r.fixtureId==id && h!=null && a!=null &&
          h>=0 && a>=0 && known!=null && known.isAfter(r.matchDate) &&
          r.status!=SmartBetAnalysisStatus.pending &&
          (selection.kickoffAt==null || r.matchDate==selection.kickoffAt)) {
        pairs.add((h,a));
      }
    }
    if (pairs.length>1) {
      return const PersonalPickReview(PersonalPickReviewStatus.disputed,null);
    }
    final score = verifiedScore(selection, records);
    if (score == null) {
      return const PersonalPickReview(PersonalPickReviewStatus.pending, null);
    }
    if (GoalVdLineVerifiedGoalTimeline.requiresTimeline(selection.currentMarket)) {
      final kickoff = selection.kickoffAt ?? _historyKickoff(selection.fixtureId, records);
      final timeline = _storedTimeline(score, selection.fixtureId, kickoff);
      final hit = timeline?.evaluate(selection.currentMarket);
      return PersonalPickReview(hit == null
          ? PersonalPickReviewStatus.unsupported
          : hit ? PersonalPickReviewStatus.correct : PersonalPickReviewStatus.wrong,
        score);
    }
    if (GoalVdLineExtraMarketsService.isExtraMarket(selection.currentMarket)) {
      final extra = const GoalVdLineExtraMarketResultService().evaluate(
        market: selection.currentMarket,
        verified: GoalVdLineVerifiedExtraOutcome(
          homeAtHalfTime: score.homeAtHalfTime,
          awayAtHalfTime: score.awayAtHalfTime,
          homeAtFullTime: score.homeGoals,
          awayAtFullTime: score.awayGoals,
        ),
      );
      return PersonalPickReview(switch (extra) {
        GoalVdLineExtraSettlement.correct => PersonalPickReviewStatus.correct,
        GoalVdLineExtraSettlement.wrong => PersonalPickReviewStatus.wrong,
        GoalVdLineExtraSettlement.unsupported => PersonalPickReviewStatus.unsupported,
      }, score);
    }
    final result = SmartBetAnalysisMarketSettlement.evaluate(
      market: selection.currentMarket,
      homeGoals: score.homeGoals,
      awayGoals: score.awayGoals,
    );
    switch (result) {
      case SmartBetAnalysisSettlement.correct:
        return PersonalPickReview(PersonalPickReviewStatus.correct, score);
      case SmartBetAnalysisSettlement.wrong:
        return PersonalPickReview(PersonalPickReviewStatus.wrong, score);
      case SmartBetAnalysisSettlement.unsupported:
        return PersonalPickReview(PersonalPickReviewStatus.unsupported, score);
    }
  }

  PersonalCouponReviewSummary summarize(
    PersonalCoupon coupon, Iterable<SmartBetAnalysisRecord> records,
  ) {
    var correct = 0;
    var wrong = 0;
    var pending = 0;
    var unsupported = 0;
    var disputed = 0;
    for (final selection in coupon.selections) {
      switch (review(selection, records).status) {
        case PersonalPickReviewStatus.correct:
          correct++;
        case PersonalPickReviewStatus.wrong:
          wrong++;
        case PersonalPickReviewStatus.pending:
          pending++;
        case PersonalPickReviewStatus.unsupported:
          unsupported++;
        case PersonalPickReviewStatus.disputed:
          disputed++;
      }
    }
    return PersonalCouponReviewSummary(
      correct: correct, wrong: wrong, pending: pending,
      unsupported: unsupported, disputed: disputed,
    );
  }

  /// Exploratory review of personal selections, not AI calibration.
  /// Repeated fixtures/markets across several slips count only once.
  List<PersonalMarketReviewSegment> marketErrors(
    Iterable<PersonalCoupon> coupons,
    Iterable<SmartBetAnalysisRecord> records,
  ) {
    final archived = records.toList(growable: false);
    final seen = <String>{};
    final groups = <String, List<PersonalSelection>>{};

    for (final coupon in coupons) {
      for (final pick in coupon.selections) {
        final reviewStatus = review(pick, archived).status;
        if (reviewStatus != PersonalPickReviewStatus.correct &&
            reviewStatus != PersonalPickReviewStatus.wrong) {
          continue;
        }
        final dedup = '${pick.fixtureId}|${pick.currentMarket.trim().toUpperCase()}|'
            '${pick.editedByUser}';
        if (!seen.add(dedup)) continue;
        final league = pick.league?.trim().isNotEmpty == true
            ? pick.league!.trim() : _historyLeague(pick.fixtureId, archived);
        final country = pick.country?.trim().isNotEmpty == true
            ? pick.country!.trim() : _historyCountry(pick.fixtureId, archived);
        final group = '${country.toLowerCase()}|${league.toLowerCase()}|'
            '${pick.currentMarket.trim().toUpperCase()}|${pick.editedByUser}';
        (groups[group] ??= []).add(pick);
      }
    }

    final segments = groups.values.map((group) {
      final first = group.first;
      final country = first.country?.trim().isNotEmpty == true
          ? first.country!.trim() : _historyCountry(first.fixtureId, archived);
      final league = first.league?.trim().isNotEmpty == true
          ? first.league!.trim() : _historyLeague(first.fixtureId, archived);
      final right = group.where((pick) =>
          review(pick, archived).status == PersonalPickReviewStatus.correct).length;
      return PersonalMarketReviewSegment(
        country: country, league: league,
        market: first.currentMarket, editedByUser: first.editedByUser,
        correct: right, wrong: group.length - right,
      );
    }).toList();

    segments.sort((a, b) {
      final wrong = b.wrong.compareTo(a.wrong);
      if (wrong != 0) return wrong;
      final count = b.sampleSize.compareTo(a.sampleSize);
      if (count != 0) return count;
      return a.league.compareTo(b.league);
    });
    return List.unmodifiable(segments);
  }

  String _historyLeague(String id, List<SmartBetAnalysisRecord> records) {
    for (final record in records) {
      if (record.fixtureId.toString() == id &&
          record.league.trim().isNotEmpty) {
        return record.league.trim();
      }
    }
    return 'Campionato N/D';
  }

  String _historyCountry(String id, List<SmartBetAnalysisRecord> records) {
    for (final record in records) {
      if (record.fixtureId.toString() == id &&
          record.country.trim().isNotEmpty) {
        return record.country.trim();
      }
    }
    return 'Paese N/D';
  }

  /// Explicit user-triggered refresh only. One backend request per date,
  /// at most [maxDays] dates, no AI requests and no background polling.
  Future<PersonalCouponRefreshReport> fetchFinished({
    required Iterable<PersonalSelection> selections,
    required Iterable<SmartBetAnalysisRecord> history,
    Future<List<dynamic>> Function(DateTime date)? fetchByDate,
    Future<List<dynamic>> Function(List<int> fixtureIds)? fetchDetails,
    DateTime? now,
    int maxDays = 5,
  }) async {
    final current = (now ?? DateTime.now()).toUtc();
    final fetch = fetchByDate ?? FootballApiService().getMatchesByDate;
    final historic = history.toList(growable: false);
    final eligible = <String, PersonalSelection>{};
    final timelineNeeded = <String>{};
    var missingKickoff = 0;

    for (final selection in selections) {
      final score = verifiedScore(selection, historic);
      final kickoff = selection.kickoffAt ?? _historyKickoff(
        selection.fixtureId, historic,
      );
      final needsTimeline = GoalVdLineVerifiedGoalTimeline.requiresTimeline(selection.currentMarket);
      if (score != null &&
          (needsTimeline
              ? _storedTimeline(score, selection.fixtureId, kickoff) != null
              : (!GoalVdLineExtraMarketsService.isExtraMarket(selection.currentMarket) ||
                 (score.homeAtHalfTime != null && score.awayAtHalfTime != null)))) {
        continue;
      }
      if (kickoff == null) {
        missingKickoff++;
        continue;
      }
      if (current.difference(kickoff.toUtc()) < const Duration(hours: 4)) {
        continue;
      }
      eligible[selection.fixtureId] = selection;
      if (needsTimeline) timelineNeeded.add(selection.fixtureId);
    }

    final byDate = <String, Set<String>>{};
    final localDates = <String, DateTime>{};
    for (final selection in eligible.values) {
      final kickoff = selection.kickoffAt ?? _historyKickoff(
        selection.fixtureId, historic,
      );
      if (kickoff == null) continue;
      final date = GoalVdLineRomeDayWindow.dates(now: kickoff, windowDays: 1).first;
      final key = '${date.year}-${date.month}-${date.day}';
      (byDate[key] ??= <String>{}).add(selection.fixtureId);
      localDates[key] = date;
    }
    final keys = byDate.keys.toList()
      ..sort((a, b) => localDates[b]!.compareTo(localDates[a]!));

    final resolved = <String, PersonalVerifiedScore>{};
    var errors = 0;
    var days = 0;
    var notFinal = 0;
    for (final key in keys.take(maxDays)) {
      List<dynamic> fixtures;
      try {
        fixtures = await fetch(localDates[key]!).timeout(const Duration(seconds: 20));
        days++;
      } catch (error) {
        debugPrint('Personal coupon result fetch failed: $error');
        errors++;
        continue;
      }
      final expected = byDate[key]!;
      final seen = <String>{};
      for (final dynamic item in fixtures) {
        if (item is! Map) continue;
        final fixture = item['fixture'];
        if (fixture is! Map) continue;
        final fixtureId = fixture['id']?.toString() ?? '';
        if (!expected.contains(fixtureId)) continue;
        if (!seen.add(fixtureId)) {
          resolved.remove(fixtureId);
          continue;
        }
        final selection = eligible[fixtureId]!;
        final kickoff = selection.kickoffAt ?? _historyKickoff(fixtureId, historic);
        final reported = DateTime.tryParse(fixture['date']?.toString() ?? '');
        if (reported != null && kickoff != null && reported.toUtc() != kickoff.toUtc()) {
          notFinal++;
          continue;
        }
        final score = _verifiedFinalScore(item, current);
        if (score == null) {
          notFinal++;
          continue;
        }
        resolved[fixtureId] = timelineNeeded.contains(fixtureId)
            ? _attachTimeline(score, Map<String, dynamic>.from(item), fixtureId, kickoff)
            : score;
      }
      notFinal += expected.difference(seen).length;
    }
    // Only explicit refresh and only event markets with a confirmed score.
    // Reuse inline events where available; at most one extra batch (20 IDs).
    final detailFetch = fetchDetails ??
        (fetchByDate == null ? FootballApiService().getFixtureDetailsByIds : null);
    final detailIds = resolved.keys
        .where((id) => timelineNeeded.contains(id) && resolved[id]!.goalTimelineJson == null)
        .map(int.tryParse).whereType<int>().where((id) => id > 0).take(20).toList();
    if (detailFetch != null && detailIds.isNotEmpty) {
      try {
        final rows = await detailFetch(detailIds).timeout(const Duration(seconds: 20));
        final expected = detailIds.map((id) => id.toString()).toSet();
        final details = <String, Map<String, dynamic>>{};
        final duplicated = <String>{};
        for (final row in rows) {
          if (row is! Map || row['fixture'] is! Map) continue;
          final id = row['fixture']['id']?.toString() ?? '';
          if (!expected.contains(id)) continue;
          if (details.containsKey(id)) duplicated.add(id);
          details[id] = Map<String, dynamic>.from(row);
        }
        for (final entry in details.entries) {
          if (duplicated.contains(entry.key)) continue;
          final selection = eligible[entry.key]!;
          final kickoff = selection.kickoffAt ?? _historyKickoff(entry.key, historic);
          resolved[entry.key] = _attachTimeline(
            resolved[entry.key]!, entry.value, entry.key, kickoff,
          );
        }
      } catch (_) {
        errors++;
      }
    }
    return PersonalCouponRefreshReport(
      scores: resolved, daysQueried: days, apiErrors: errors,
      fixturesEligible: eligible.length,
      fixturesNotFinal: notFinal,
      missingKickoff: missingKickoff,
    );
  }

  GoalVdLineVerifiedGoalTimeline? _storedTimeline(
    PersonalVerifiedScore score, String fixtureId, DateTime? kickoff,
  ) {
    final id = int.tryParse(fixtureId);
    final raw = score.goalTimelineJson;
    if (id == null || kickoff == null || raw == null) return null;
    try {
      final payload = jsonDecode(raw);
      if (payload is! Map<String, dynamic>) return null;
      final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(
        payload, expectedFixtureId: id, expectedKickoff: kickoff,
      );
      return timeline?.matchesScore(
        homeFt: score.homeGoals, awayFt: score.awayGoals,
        homeHt: score.homeAtHalfTime, awayHt: score.awayAtHalfTime,
      ) == true ? timeline : null;
    } catch (_) {
      return null;
    }
  }

  PersonalVerifiedScore _attachTimeline(
    PersonalVerifiedScore score, Map<String, dynamic> payload,
    String fixtureId, DateTime? kickoff,
  ) {
    final id = int.tryParse(fixtureId);
    if (id == null || kickoff == null) return score;
    final timeline = GoalVdLineVerifiedGoalTimeline.fromFixture(
      payload, expectedFixtureId: id, expectedKickoff: kickoff,
    );
    if (timeline == null || !timeline.matchesScore(
        homeFt: score.homeGoals, awayFt: score.awayGoals,
        homeHt: score.homeAtHalfTime, awayHt: score.awayAtHalfTime)) return score;
    return PersonalVerifiedScore(
      homeGoals: score.homeGoals, awayGoals: score.awayGoals,
      homeAtHalfTime: score.homeAtHalfTime, awayAtHalfTime: score.awayAtHalfTime,
      verifiedAt: score.verifiedAt, goalTimelineJson: jsonEncode(timeline.toSnapshot()),
    );
  }

  DateTime? _historyKickoff(
    String id, Iterable<SmartBetAnalysisRecord> records,
  ) {
    for (final record in records) {
      if (record.fixtureId.toString() == id) return record.matchDate;
    }
    return null;
  }

  PersonalVerifiedScore? _verifiedFinalScore(
    Map fixtureResponse, DateTime checkedAt,
  ) {
    final outcome = const GoalVdLineExtraMarketResultService().fromApiFixture(
      Map<String, dynamic>.from(fixtureResponse),
    );
    if (outcome == null) return null;
    final homeHt = outcome.homeAtHalfTime;
    final awayHt = outcome.awayAtHalfTime;
    final validHt = homeHt != null && awayHt != null &&
        homeHt <= outcome.homeAtFullTime! &&
        awayHt <= outcome.awayAtFullTime!;
    return PersonalVerifiedScore(
      homeGoals: outcome.homeAtFullTime!,
      awayGoals: outcome.awayAtFullTime!,
      verifiedAt: checkedAt,
      homeAtHalfTime: validHt ? homeHt : null,
      awayAtHalfTime: validHt ? awayHt : null,
    );
  }
}
