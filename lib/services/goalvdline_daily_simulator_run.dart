import 'package:flutter/foundation.dart';

import '../ai/goalvdline_autonomous_simulator.dart';
import '../models/match_model.dart';
import 'goalvdline_daily_simulator_history.dart';
import 'goalvdline_daily_simulator_memory.dart';
import 'goalvdline_daily_simulator_selection.dart';

/// The worker receives only fixture identity, time and verified shot evidence.
/// Neither the mutable MatchModel odds fields nor other engines cross this
/// boundary. This also keeps the isolate payload independent of UI objects.
class DailySimulatorInput {
  final int fixtureId, homeId, awayId, leagueId;
  final DateTime kickoff, asOf;
  final bool goalsOnly, neutral;
  final List<SimulatorMatchEvidence> evidence;
  DailySimulatorInput(DailySimulatorCandidate candidate, this.asOf)
    : fixtureId = candidate.match.fixtureId,
      homeId = candidate.match.homeTeamId,
      awayId = candidate.match.awayTeamId,
      leagueId = candidate.match.leagueId,
      kickoff = candidate.kickoff,
      goalsOnly = candidate.goalsOnly,
      neutral = candidate.match.leagueType != 'domestic' || candidate.match.isEuropeanCup || candidate.match.isNational,
      evidence = List.unmodifiable(candidate.history);
}

const dailySimulationCount = 20000;

/// Top-level, sendable callback. No provider, cache or UI operations here.
AutonomousSimulationReport? simulateDailyFixture(DailySimulatorInput input) =>
  const GoalVdLineAutonomousSimulator().simulate(
    history: input.evidence, fixtureId: input.fixtureId,
    homeId: input.homeId, awayId: input.awayId,
    competition: '${input.leagueId}', kickoff: input.kickoff,
    asOf: input.asOf, neutral: input.neutral, goalsOnly: input.goalsOnly,
    simulations: dailySimulationCount,
  );

Future<AutonomousSimulationReport?> _runInIsolate(DailySimulatorInput input) =>
  compute(simulateDailyFixture, input, debugLabel: 'daily-simulator');

class DailySimulatorMatchReport {
  final DailySimulatorCandidate candidate;
  final DateTime asOf, completedAt;
  final AutonomousSimulationReport simulation;
  final DailySimulatorCaptureStatus memoryStatus;
  const DailySimulatorMatchReport({
    required this.candidate, required this.asOf, required this.completedAt,
    required this.simulation,
    this.memoryStatus = DailySimulatorCaptureStatus.notEnabled,
  });
  /// Observations, not a calibrated probability of correctness.
  int get homeMatches => simulation.homeProfile.matches;
  int get awayMatches => simulation.awayProfile.matches;
  int get competitionMatches => simulation.referenceMatches;
}

enum DailySimulatorSkipReason { kickoffReached, invalidEvidence, workerFailure, clockChanged }

class DailySimulatorSkippedMatch {
  final int fixtureId;
  final DailySimulatorSkipReason reason;
  const DailySimulatorSkippedMatch(this.fixtureId, this.reason);
}

class DailySimulatorRunResult {
  final DailySimulatorEvidenceResult evidence;
  final List<DailySimulatorMatchReport> reports;
  final List<DailySimulatorSkippedMatch> skipped;
  final bool cancelled;
  const DailySimulatorRunResult({
    required this.evidence, required this.reports,
    required this.skipped, required this.cancelled,
  });
  int get totalSimulations => reports.fold(0, (n, r) => n + r.simulation.simulations);
  int get remainingToTarget {
    final missing = DailySimulatorSelection.target - reports.length;
    return missing > 0 ? missing : 0;
  }
}

/// Explicit foreground run. One worker at a time keeps the iPhone UI
/// responsive and avoids concurrent 20,000-trial jobs for the same screen.
/// Production captures each completed pre-kickoff report in a separate ledger.
class DailySimulatorRunService {
  final DailySimulatorHistory history;
  final DateTime Function() clock;
  final DailySimulatorMemory? memory;
  final Future<AutonomousSimulationReport?> Function(DailySimulatorInput) _worker;
  bool _running = false;

  DailySimulatorRunService({
    required this.history, required this.clock, this.memory,
    Future<AutonomousSimulationReport?> Function(DailySimulatorInput)? worker,
  }) : _worker = worker ?? _runInIsolate;

  factory DailySimulatorRunService.production() => DailySimulatorRunService(
    history: DailySimulatorHistory.production(),
    memory: DailySimulatorMemory.instance,
    clock: () => DateTime.now().toUtc(),
  );

  Future<DailySimulatorRunResult> run(Iterable<MatchModel> fixtures, {
    bool enrich = true,
    void Function(String message)? onProgress,
    bool Function()? cancelled,
  }) async {
    if (_running) throw StateError('Simulator already running');
    _running = true;
    try {
      bool isCancelled() => cancelled?.call() ?? false;
      onProgress?.call('Verifica storico disponibile');
      final evidence = await history.collect(fixtures, enrich: enrich,
        onProgress: onProgress, cancelled: isCancelled);
      final reports = <DailySimulatorMatchReport>[];
      final skipped = <DailySimulatorSkippedMatch>[];
      final candidates = evidence.candidates;
      for (var index = 0; index < candidates.length; index++) {
        if (isCancelled()) break;
        final candidate = candidates[index], id = candidate.match.fixtureId;
        final before = clock().toUtc();
        if (before.isBefore(evidence.asOf)) {
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.clockChanged));
          continue;
        }
        if (!before.isBefore(candidate.kickoff)) {
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.kickoffReached));
          continue;
        }
        onProgress?.call('Simulazione ${index + 1}/${candidates.length}: '
          '${candidate.match.homeTeam} - ${candidate.match.awayTeam}');
        if (isCancelled()) break;
        AutonomousSimulationReport? report;
        try {
          report = await _worker(DailySimulatorInput(candidate, evidence.asOf));
        } catch (_) {
          if (isCancelled()) break;
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.workerFailure));
          continue;
        }
        if (isCancelled()) break;
        final after = clock().toUtc();
        if (after.isBefore(before)) {
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.clockChanged));
          continue;
        }
        if (!after.isBefore(candidate.kickoff)) {
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.kickoffReached));
          continue;
        }
        if (report == null) {
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.invalidEvidence));
          continue;
        }
        if (report.simulations != dailySimulationCount || report.goalsOnly != candidate.goalsOnly ||
            report.referenceMatches != candidate.competitionMatches ||
            report.homeProfile.matches != candidate.homeMatches ||
            report.awayProfile.matches != candidate.awayMatches) {
          skipped.add(DailySimulatorSkippedMatch(id, DailySimulatorSkipReason.workerFailure));
          continue;
        }
        var memoryStatus = DailySimulatorCaptureStatus.notEnabled;
        final archive = memory;
        if (archive != null) {
          try {
            memoryStatus = await archive.capture(match: candidate.match, asOf: evidence.asOf,
              completedAt: after, simulation: report);
          } catch (_) {
            // Storage failure must not invalidate an otherwise valid simulation.
            memoryStatus = DailySimulatorCaptureStatus.unavailable;
          }
        }
        // A report completed before cancellation is valid even if the
        // user requested cancellation while its memory write was finishing.
        reports.add(DailySimulatorMatchReport(candidate: candidate,
          asOf: evidence.asOf, completedAt: after, simulation: report,
          memoryStatus: memoryStatus));
        onProgress?.call('Completate ${reports.length}/${candidates.length} partite');
      }
      return DailySimulatorRunResult(evidence: evidence,
        reports: List.unmodifiable(reports), skipped: List.unmodifiable(skipped),
        cancelled: isCancelled());
    } finally {
      _running = false;
    }
  }
}
