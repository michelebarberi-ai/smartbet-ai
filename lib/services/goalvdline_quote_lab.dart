import 'dart:math' as math;

/// Independent, offline research model. No sporting inputs, no betting
/// execution, no coupling with any official forecast or coupon.
class QuoteLabOdds {
  final double home, draw, away;
  const QuoteLabOdds(this.home, this.draw, this.away);
  List<double> get values => [home, draw, away];
  bool get valid => values.every((q) => q.isFinite && q > 1 && q <= 1000)
      && margin >= -0.000001 && margin <= 0.50;
  double get margin => 1/home + 1/draw + 1/away - 1;
  List<double> get baseline => values.map((q) => (1/q)/(1+margin)).toList();
}

class QuoteLabSample {
  final String id, bookmaker, phase;
  final DateTime kickoff, quotedAt, knownAt;
  final QuoteLabOdds odds;
  final int outcome;
  const QuoteLabSample({required this.id, required this.bookmaker,
    required this.phase, required this.kickoff, required this.quotedAt,
    required this.knownAt, required this.odds, required this.outcome});
  bool get valid => id.trim().isNotEmpty && bookmaker.trim().isNotEmpty &&
      const {'opening','closing','prematch'}.contains(phase) &&
      quotedAt.isBefore(kickoff) && knownAt.isAfter(kickoff) &&
      odds.valid && outcome >= 0 && outcome < 3;
}

class QuoteLabEstimate {
  final List<double> baseline;
  final List<double>? frequency, candidate;
  final int sampleSize, days;
  const QuoteLabEstimate(this.baseline, this.frequency, this.candidate,
    this.sampleSize, this.days);
  int? get mostFrequent => _uniqueMaximum(frequency);
  int? get mostLikelyCandidate => _uniqueMaximum(candidate);
  int? _uniqueMaximum(List<double>? values) {
    if (values == null) return null;
    final sorted = [0,1,2]..sort((a,b) => values[b].compareTo(values[a]));
    return (values[sorted[0]]-values[sorted[1]]).abs() < 1e-10
      ? null : sorted.first;
  }
}

class QuoteLabValidation {
  final int evaluated, eligible, days;
  final double? baselineBrier, candidateBrier;
  const QuoteLabValidation(this.evaluated, this.eligible, this.days,
    this.baselineBrier, this.candidateBrier);
  bool get adequate => evaluated >= 100 && days >= 30;
}


/// Frozen chronological audit, separate from the operational quote estimate.
/// Coverage is essential: paired scores concern only eligible holdout rows.
class QuoteLabFrozenAudit {
  final int training, holdout, evaluated, days;
  final double? allBaselineBrier, baselineBrier, candidateBrier;
  final double? baselineLogLoss, candidateLogLoss;
  const QuoteLabFrozenAudit({required this.training, required this.holdout,
    required this.evaluated, required this.days, this.allBaselineBrier,
    this.baselineBrier, this.candidateBrier, this.baselineLogLoss,
    this.candidateLogLoss});
  double? get coverage => holdout == 0 ? null : evaluated / holdout;
  bool get adequate => evaluated >= 100 && days >= 30 &&
    (coverage ?? 0) >= .5;
  bool get eligibleForFurtherStudy => adequate &&
    candidateBrier != null && baselineBrier != null &&
    candidateLogLoss != null && baselineLogLoss != null &&
    baselineBrier! - candidateBrier! >= .002 &&
    candidateLogLoss! <= baselineLogLoss!;
}

/// Fixed neighbourhood and shrinkage, declared before seeing outcomes.
/// For a given source and quote phase, use distinct historical fixtures.
/// Holdout is a chronological split; no parameter tuning on holdout.
class GoalVdLineQuoteLab {
  const GoalVdLineQuoteLab();
  static const version = 'B85_QUOTE_NEIGHBOUR_V1';
  static const minimumSamples = 100;
  static const minimumDays = 30;
  static const probabilityRadius = 0.035;
  static const marginRadius = 0.04;
  static const priorWeight = 50.0;

  List<QuoteLabSample> clean(Iterable<QuoteLabSample> rows) {
    final unique = <String, QuoteLabSample>{};
    final conflicts = <String>{};
    for (final row in rows) {
      if (!row.valid) continue;
      final key = row.id.trim();
      final old = unique[key];
      if (old != null && (old.kickoff != row.kickoff ||
          old.outcome != row.outcome || old.knownAt != row.knownAt ||
          old.quotedAt != row.quotedAt ||
          old.bookmaker != row.bookmaker || old.phase != row.phase ||
          old.odds.home != row.odds.home || old.odds.draw != row.odds.draw ||
          old.odds.away != row.odds.away)) conflicts.add(key);
      unique.putIfAbsent(key, () => row);
    }
    for (final id in conflicts) { unique.remove(id); }
    return unique.values.toList()..sort((a,b) => a.kickoff.compareTo(b.kickoff));
  }

  String _day(DateTime date) => date.toUtc().toIso8601String().substring(0,10);

  QuoteLabEstimate estimate({required QuoteLabOdds odds,
    required Iterable<QuoteLabSample> history, required String bookmaker,
    required String phase, required DateTime asOf, String? excludeId}) {
    if (!odds.valid) throw ArgumentError('Quote non valide o margine anomalo');
    final p = odds.baseline;
    final rows = clean(history.where((r) =>
      r.bookmaker == bookmaker && r.phase == phase && r.knownAt.isBefore(asOf)));
    return _estimateClean(odds, p, rows, asOf, excludeId);
  }

  QuoteLabEstimate _estimateClean(QuoteLabOdds odds, List<double> p,
      List<QuoteLabSample> rows, DateTime cutoff, String? excludeId) {
    final hits = [0,0,0];
    final days = <String>{};
    var n = 0;
    for (final row in rows) {
      if (row.id == excludeId || !row.knownAt.isBefore(cutoff) ||
          (row.odds.margin-odds.margin).abs() > marginRadius) continue;
      final q = row.odds.baseline;
      if ([0,1,2].any((i) => (q[i]-p[i]).abs() > probabilityRadius)) continue;
      n++; hits[row.outcome]++; days.add(_day(row.kickoff));
    }
    if (n < minimumSamples || days.length < minimumDays) {
      return QuoteLabEstimate(p, null, null, n, days.length);
    }
    return QuoteLabEstimate(p, hits.map((h) => h/n).toList(),
      [for (var i=0;i<3;i++) (hits[i]+priorWeight*p[i])/(n+priorWeight)],
      n, days.length);
  }

  QuoteLabValidation validate(Iterable<QuoteLabSample> history, {
    required String bookmaker, required String phase, required DateTime asOf,
  }) {
    final rows = clean(history.where((r) => r.bookmaker == bookmaker &&
      r.phase == phase && r.knownAt.isBefore(asOf)));
    if (rows.length < 2) return const QuoteLabValidation(0,0,0,null,null);
    final cutoff = rows[(rows.length*0.8).floor()].kickoff;
    final train = rows.where((r) => r.kickoff.isBefore(cutoff) &&
      r.knownAt.isBefore(cutoff)).toList();
    final test = rows.where((r) => !r.kickoff.isBefore(cutoff)).toList();
    var n=0; var base=0.0; var candidate=0.0;
    final days = <String>{};
    for (final r in test) {
      final result = _estimateClean(r.odds,r.odds.baseline,train,r.quotedAt,r.id);
      final c = result.candidate;
      if (c == null) continue;
      n++; days.add(_day(r.kickoff));
      for (var i=0;i<3;i++) {
        final y = r.outcome == i ? 1.0 : 0.0;
        final a = result.baseline[i]-y, b=c[i]-y;
        base += a*a; candidate += b*b;
      }
    }
    return QuoteLabValidation(n,test.length,days.length,
      n==0?null:base/n,n==0?null:candidate/n);
  }


  /// Freeze both model parameters and available history before the first
  /// holdout quote. Use a predeclared date, never optimize it on the holdout.
  QuoteLabFrozenAudit auditFrozen(Iterable<QuoteLabSample> history, {
    required String bookmaker, required String phase,
    required DateTime freeze, required DateTime asOf,
  }) {
    if (!freeze.isBefore(asOf)) throw ArgumentError('Invalid audit cutoff');
    final rows = clean(history.where((r) => r.bookmaker == bookmaker &&
      r.phase == phase && r.knownAt.isBefore(asOf)));
    final train = rows.where((r) => r.knownAt.isBefore(freeze)).toList();
    final test = rows.where((r) => r.quotedAt.isAfter(freeze)).toList();
    double all = 0, base = 0, candidate = 0, baseLog = 0, candidateLog = 0;
    var n = 0;
    final days = <String>{};
    double brier(List<double> p, int outcome) {
      double score = 0;
      for (var i = 0; i < 3; i++) {
        final d = p[i] - (i == outcome ? 1.0 : 0.0);
        score += d * d;
      }
      return score;
    }
    for (final r in test) {
      final p = r.odds.baseline;
      final b = brier(p, r.outcome);
      all += b;
      final c = _estimateClean(r.odds, p, train, freeze, r.id).candidate;
      if (c == null) continue;
      n++;
      days.add(_day(r.kickoff));
      base += b;
      candidate += brier(c, r.outcome);
      baseLog -= math.log(p[r.outcome].clamp(1e-12, 1.0));
      candidateLog -= math.log(c[r.outcome].clamp(1e-12, 1.0));
    }
    return QuoteLabFrozenAudit(training: train.length, holdout: test.length,
      evaluated: n, days: days.length,
      allBaselineBrier: test.isEmpty ? null : all / test.length,
      baselineBrier: n == 0 ? null : base / n,
      candidateBrier: n == 0 ? null : candidate / n,
      baselineLogLoss: n == 0 ? null : baseLog / n,
      candidateLogLoss: n == 0 ? null : candidateLog / n);
  }

  /// Explicit import of externally sourced rows, not independent verification.
  /// UTC timestamps must include Z, so no ambiguity about the cutoff.
  /// One source/phase per file; unquoted CSV, no invented observations.
  List<QuoteLabSample> parseCsv(String text, {
    required String bookmaker, required String phase,
  }) {
    if (text.length > 2000000) throw const FormatException('Archivio troppo grande');
    final lines = text.trim().split(RegExp(r'\r?\n'));
    if (lines.isEmpty || lines.first.trim() !=
        'id,kickoff,quoted_at,known_at,1,X,2,result') {
      throw const FormatException('Intestazione CSV non valida');
    }
    if (lines.length > 10001) throw const FormatException('Massimo 10000 righe');
    DateTime utc(String value) {
      if (!value.endsWith('Z')) throw const FormatException('Timestamp UTC richiesto');
      return DateTime.parse(value);
    }
    final result = <QuoteLabSample>[];
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      final c = line.split(',').map((v)=>v.trim()).toList();
      if(c.length != 8) throw const FormatException('Riga CSV non valida');
      final r = QuoteLabSample(id:c[0],bookmaker:bookmaker.trim(),phase:phase,
        kickoff:utc(c[1]),quotedAt:utc(c[2]),knownAt:utc(c[3]),
        odds:QuoteLabOdds(double.parse(c[4]),double.parse(c[5]),double.parse(c[6])),
        outcome:const ['1','X','2'].indexOf(c[7]));
      if(!r.valid) throw const FormatException('Quote, date o esito non validi');
      result.add(r);
    }
    return clean(result);
  }
}
