// Offline only. No user data belongs in the repository.
// flutter test --dart-define=DATA=/absolute/path.json --dart-define=CUTOFF=2026-11-30T23:00:00Z test/audit/goalvdline_priced_replay.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_prediction_quality.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_historical_calibration_service.dart';

void main() {
  test('Replay the priced cohort with a frozen training period', () {
    final cutoff = DateTime.parse(const String.fromEnvironment('CUTOFF'));
    expect(cutoff.isUtc, isTrue);
    final json = jsonDecode(
      File(const String.fromEnvironment('DATA')).readAsStringSync(),
    );
    final end = DateTime.parse(json['generatedAtUtc']);
    final raw = json['data']['analysisHistory'] as List;
    final history = raw
        .map((r) => SmartBetAnalysisRecord.fromJson(r, observedAtLoad: end))
        .whereType<SmartBetAnalysisRecord>()
        .toList();
    expect(history.length, raw.length);
    final data = GoalVdLinePredictionQuality.fromHistory(history, asOf: end);
    for (final engine in [
      SmartBetAnalysisEngine.smartBet,
      SmartBetAnalysisEngine.diego,
    ]) {
      final overall = data.verified.where((r) => r.engine == engine).toList();
      final priced = data.priced.where((r) => r.engine == engine).toList();
      final train = priced
          .where((r) => r.outcomeKnownBy!.isBefore(cutoff))
          .toList();
      final testRows = priced
          .where((r) => !r.matchDate.isBefore(cutoff))
          .toList();
      final trainIds = train.map((r) => r.fixtureId).toSet();
      expect(
        trainIds.intersection(testRows.map((r) => r.fixtureId).toSet()),
        isEmpty,
      );
      final original = GoalVdLineAccuracy.fromRows(testRows);
      final candidate = GoalVdLineAccuracy();
      int changed = 0, early = 0;
      for (final r in testRows) {
        final lateEnough = !r.firstSeenAt.isBefore(cutoff);
        if (!lateEnough) early++;
        // Lock the training window. For early entries move the cutoff
        // further back to the original prediction time to avoid leakage.
        final result = const SmartBetHistoricalCalibrationService().evaluate(
          engine: engine,
          market: r.market,
          probability: r.probability!,
          asOf: lateEnough ? cutoff : r.firstSeenAt,
          records: train,
          fixtureId: r.fixtureId,
        );
        if ((result.original - result.calibrated).abs() > 1e-12) changed++;
        candidate.add(
          correct: r.status == SmartBetAnalysisStatus.correct,
          probability: result.calibrated,
        );
      }
      final all = GoalVdLineAccuracy.fromRows(overall);
      final available = GoalVdLineAccuracy.fromRows(priced);
      final monthly = overall.where((r) => !r.matchDate.isBefore(cutoff));
      final byBand = <String, String>{};
      for (final band in GoalVdLinePriceBand.values) {
        final block = GoalVdLineAccuracy.fromRows(
          monthly.where((r) => GoalVdLinePriceBand.of(r.quotedOdd) == band),
        );
        byBand[band.name] = '${block.hits}/${block.count}';
      }
      final expensive = GoalVdLineAccuracy.fromRows(
        testRows.where(
          (r) =>
              r.sources.contains(SmartBetAnalysisSource.aiCoupon) &&
              r.quotedOdd! >= 1.5,
        ),
      );
      // ignore: avoid_print
      print(
        jsonEncode({
          'engine': engine.name,
          'all': '${all.hits}/${all.count}',
          'priced': '${available.hits}/${available.count}',
          'training': train.length,
          'games': trainIds.length,
          'test': '${original.hits}/${original.count}',
          'bands': byBand,
          'early': early,
          'changed': changed,
          'meanBefore': original.expected,
          'meanAfter': candidate.expected,
          'brierBefore': original.brier,
          'brierAfter': candidate.brier,
          'coupon150': '${expensive.hits}/${expensive.count}',
          'p150': expensive.expected,
        }),
      );
      expect(candidate.hits, original.hits);
      expect(candidate.count, original.count);
    }
  });
}
