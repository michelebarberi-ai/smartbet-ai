import '../models/match_model.dart';

/// Pre-match analysis only. Live events have their own analysis flow.
/// An unknown status is accepted only with a valid future kickoff, matching
/// the existing Combinazioni rule. No historical fixtures are reanalysed.
class GoalVdLinePrematchEligibility {
  const GoalVdLinePrematchEligibility._();

  static bool allows(MatchModel match, {DateTime? now}) =>
      allowsStatus(match.statusShort, match.date, now: now);

  static bool allowsStatus(String status, String kickoff, {DateTime? now}) {
    final normalized = status.trim().toUpperCase();
    if (normalized.isNotEmpty && normalized != 'NS') return false;
    final start = DateTime.tryParse(kickoff);
    return start != null && start.isAfter(now ?? DateTime.now());
  }
}
