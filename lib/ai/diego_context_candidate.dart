import 'dart:math' as math;

/// One pre-match contextual observation. Verification is the responsibility
/// of the source adapter, not inferred from the text or a non-empty source.
enum DiegoContextKind {
  rest, availability, lineup, seasonalObjective, coachChange,
  tacticalMatchup, travel, weather, documentedNews,
}
enum DiegoEvidenceStatus { documented, hypothesis }

class DiegoContextEvidence {
  final int fixtureId, teamId;
  final DiegoContextKind kind;
  final DiegoEvidenceStatus status;
  final String source, statement;
  final DateTime publishedAt, observedAt;
  // Rest is hours since the previous completed match. Other kinds are
  // qualitative in V1; the model must not invent a numeric effect.
  final double? restHours;
  const DiegoContextEvidence({required this.fixtureId, required this.teamId,
    required this.kind, required this.status, required this.source,
    required this.statement, required this.publishedAt,
    required this.observedAt, this.restHours});

  bool usableAt(DateTime cutoff) =>
      source.trim().isNotEmpty && statement.trim().isNotEmpty &&
      !publishedAt.isAfter(observedAt) && !observedAt.isAfter(cutoff) &&
      (kind == DiegoContextKind.rest
        ? restHours != null && restHours!.isFinite && restHours! >= 0
        : restHours == null);

  bool agreesWith(DiegoContextEvidence other) =>
      kind == DiegoContextKind.rest
        ? restHours == other.restHours
        : statement.trim() == other.statement.trim();
}

/// Own Diego sporting baseline. Caller must attest native Diego provenance,
/// with a timestamped snapshot. Do not pass SmartBet or Meta probabilities.
class DiegoNativeBaseline {
  final int fixtureId, homeId, awayId;
  final DateTime kickoff, recordedAt, inputsKnownAt;
  final double homeExpectedGoals, awayExpectedGoals;
  final bool restAlreadyIncluded;
  const DiegoNativeBaseline({required this.fixtureId, required this.homeId,
    required this.awayId, required this.kickoff, required this.recordedAt,
    required this.inputsKnownAt, required this.homeExpectedGoals,
    required this.awayExpectedGoals, required this.restAlreadyIncluded});

  bool validAt(DateTime cutoff) => fixtureId > 0 && homeId > 0 &&
    awayId > 0 && homeId != awayId && cutoff.isBefore(kickoff) &&
    !recordedAt.isAfter(cutoff) && !inputsKnownAt.isAfter(recordedAt) &&
    homeExpectedGoals.isFinite && awayExpectedGoals.isFinite &&
    homeExpectedGoals > 0 && awayExpectedGoals > 0 &&
    homeExpectedGoals <= 8 && awayExpectedGoals <= 8;
}

class DiegoContextDistribution {
  final double home, draw, away, over25, bothScore;
  final double homeExpectedGoals, awayExpectedGoals;
  const DiegoContextDistribution({required this.home, required this.draw,
    required this.away, required this.over25, required this.bothScore,
    required this.homeExpectedGoals, required this.awayExpectedGoals});
}

class DiegoContextReview {
  final List<DiegoContextEvidence> documented, hypotheses;
  final Set<(int, DiegoContextKind)> conflicts, unknown;
  final DiegoContextDistribution baseline, restScenario;
  final bool restScenarioApplied;
  const DiegoContextReview({required this.documented,
    required this.hypotheses, required this.conflicts, required this.unknown,
    required this.baseline, required this.restScenario,
    required this.restScenarioApplied});
}

/// Research-only. Native Diego baseline versus an explicit rest sensitivity
/// scenario. Other contextual evidence is surfaced, not silently quantified.
/// Never treats a hypothesis as a fact; no bookmaker or sibling engine inputs.
class DiegoContextCandidate {
  const DiegoContextCandidate();
  static const modelVersion = 'B92_DIEGO_CONTEXT_V1';
  static const parameterVersion = 'rest_sensitivity_research_v1';

  DiegoContextReview? review({
    required DiegoNativeBaseline baseline,
    required Iterable<DiegoContextEvidence> evidence,
    required DateTime asOf,
  }) {
    if (!baseline.validAt(asOf)) return null;
    final facts = <(int, DiegoContextKind), DiegoContextEvidence>{};
    final hypotheses = <DiegoContextEvidence>[];
    final conflicts = <(int, DiegoContextKind)>{};
    for (final item in evidence) {
      if (item.fixtureId != baseline.fixtureId ||
          (item.teamId != baseline.homeId && item.teamId != baseline.awayId) ||
          !item.usableAt(asOf)) continue;
      if (item.status == DiegoEvidenceStatus.hypothesis) {
        hypotheses.add(item);
        continue;
      }
      final key = (item.teamId, item.kind);
      final previous = facts[key];
      if (previous != null && !previous.agreesWith(item)) {
        conflicts.add(key);
      }
      // Equivalent observations: choose the earliest observed record,
      // with source and statement as deterministic tie breakers.
      if (previous == null || _compare(item, previous) < 0) {
        facts[key] = item;
      }
    }
    for (final key in conflicts) {
      facts.remove(key);
    }
    final unknown = <(int, DiegoContextKind)>{
      for (final team in [baseline.homeId, baseline.awayId])
        for (final kind in DiegoContextKind.values)
          if (!facts.containsKey((team, kind)) &&
              !conflicts.contains((team, kind))) (team, kind),
    };
    final h = baseline.homeExpectedGoals, a = baseline.awayExpectedGoals;
    final native = _distribution(h, a);
    final homeRest = facts[(baseline.homeId, DiegoContextKind.rest)]?.restHours;
    final awayRest = facts[(baseline.awayId, DiegoContextKind.rest)]?.restHours;
    // Explicit, unvalidated sensitivity hypothesis, NOT a learned coefficient.
    // Requires both teams' rest and a baseline that does not already use rest.
    final comparable = !baseline.restAlreadyIncluded &&
        homeRest != null && awayRest != null;
    final hf = comparable ? _restFactor(homeRest ?? 96) : 1.0;
    final af = comparable ? _restFactor(awayRest ?? 96) : 1.0;
    final applied = comparable && (hf != 1 || af != 1);
    return DiegoContextReview(
      documented: List.unmodifiable(facts.values.toList()..sort(_compare)),
      hypotheses: List.unmodifiable(hypotheses..sort(_compare)),
      conflicts: Set.unmodifiable(conflicts), unknown: Set.unmodifiable(unknown),
      baseline: native,
      restScenario: applied ? _distribution(h * hf, a * af) : native,
      restScenarioApplied: applied,
    );
  }

  static int _compare(DiegoContextEvidence a, DiegoContextEvidence b) {
    var c = a.observedAt.compareTo(b.observedAt);
    if (c != 0) return c;
    c = a.source.compareTo(b.source);
    if (c != 0) return c;
    c = a.statement.compareTo(b.statement);
    if (c != 0) return c;
    c = a.teamId.compareTo(b.teamId);
    if (c != 0) return c;
    return a.kind.index.compareTo(b.kind.index);
  }

  static double _restFactor(double hours) {
    final shortfall = ((96 - hours) / 24).clamp(0.0, 3.0).toDouble();
    return math.exp(-.035 * shortfall);
  }

  static List<double> _poisson(double lambda) {
    final p = <double>[math.exp(-lambda)];
    for (var i = 1; i <= 60; i++) {
      p.add(p.last * lambda / i);
    }
    final mass = p.fold<double>(0, (a, b) => a + b);
    return p.map((v) => v / mass).toList(growable: false);
  }

  static DiegoContextDistribution _distribution(double h, double a) {
    final ph = _poisson(h), pa = _poisson(a);
    double win = 0, draw = 0, loss = 0, over = 0, btts = 0;
    for (var i = 0; i < ph.length; i++) {
      for (var j = 0; j < pa.length; j++) {
        final p = ph[i] * pa[j];
        if (i > j) { win += p; } else if (i == j) { draw += p; }
        else { loss += p; }
        if (i + j >= 3) over += p;
        if (i > 0 && j > 0) btts += p;
      }
    }
    final mass = win + draw + loss;
    return DiegoContextDistribution(home: win / mass, draw: draw / mass,
      away: loss / mass, over25: over / mass, bothScore: btts / mass,
      homeExpectedGoals: h, awayExpectedGoals: a);
  }
}
