import 'package:flutter/material.dart';

import '../services/smartbet_analysis_history_store.dart';
import '../services/smartbet_scorer_learning_service.dart';
import 'goalvdline_home_league_ranking_panel.dart';
import 'goalvdline_home_market_ranking_panel.dart';
import 'goalvdline_prediction_quality_panel.dart';
import '../services/goalvdline_prediction_quality.dart';

/// A minimal, non-technical public summary.
/// It intentionally excludes legacy retrospective copies and never presents
/// an across-market hit rate as the probability of the next fixture.
class GoalVdLinePublicLearningSummary {
  final int verifiedPredictions;
  final int distinctFixtures;
  final int pendingPredictions;
  final int verifiedMatchDays;
  final int smartBetVerified;
  final int diegoVerified;
  final int smartBetCorrect;
  final int diegoCorrect;
  final int scorerVerified;
  final int scorerScored;

  const GoalVdLinePublicLearningSummary({
    required this.verifiedPredictions,
    required this.distinctFixtures,
    required this.pendingPredictions,
    required this.verifiedMatchDays,
    required this.smartBetVerified,
    required this.diegoVerified,
    this.smartBetCorrect = 0,
    this.diegoCorrect = 0,
    this.scorerVerified = 0,
    this.scorerScored = 0,
  });

  static GoalVdLinePublicLearningSummary fromRecords(
    Iterable<SmartBetAnalysisRecord> records, {
    DateTime? asOf,
    Iterable<SmartBetScorerLearningRecord> scorerRecords = const [],
  }) {
    final now = (asOf ?? DateTime.now()).toUtc();
    final unique = <String>{};
    final fixtureIds = <int>{};
    final matchDays = <String>{};
    var resolved = 0;
    var pending = 0;
    var smartBet = 0;
    var diego = 0;
    var smartBetCorrect = 0;
    var diegoCorrect = 0;
    var scorerVerified = 0;
    var scorerScored = 0;

    for (final r in records) {
      if (!GoalVdLinePredictionQuality.namedEngine(r) ||
          !r.prospectiveEligible ||
          r.fixtureId <= 0 ||
          !r.firstSeenAt.toUtc().isBefore(r.matchDate.toUtc()) ||
          r.firstSeenAt.toUtc().isAfter(now)) {
        continue;
      }
      if (!unique.add(r.key)) continue;
      if (r.status == SmartBetAnalysisStatus.pending) {
        if (r.matchDate.toUtc().isAfter(now)) pending++;
        continue;
      }
      if (r.status != SmartBetAnalysisStatus.correct &&
          r.status != SmartBetAnalysisStatus.wrong) {
        continue;
      }
      final known = r.outcomeKnownBy?.toUtc();
      if (known == null ||
          !known.isAfter(r.matchDate.toUtc()) ||
          known.isAfter(now) ||
          r.actualHomeGoals == null ||
          r.actualAwayGoals == null) {
        continue;
      }
      resolved++;
      fixtureIds.add(r.fixtureId);
      matchDays.add(r.matchDate.toUtc().toIso8601String().substring(0, 10));
      if (r.engine == SmartBetAnalysisEngine.smartBet) {
        smartBet++;
        if (r.status == SmartBetAnalysisStatus.correct) smartBetCorrect++;
      }
      if (r.engine == SmartBetAnalysisEngine.diego) {
        diego++;
        if (r.status == SmartBetAnalysisStatus.correct) diegoCorrect++;
      }
    }

    // Marcatori use a separate verified pre-match archive. Never fold
    // its hit rate into the fixture-market accuracy denominators.
    final scorerKeys = <String>{};
    for (final r in scorerRecords) {
      if (!r.isResolved ||
          !r.predictedAt.toUtc().isBefore(r.kickoffAt.toUtc()) ||
          !r.resolvedAt!.toUtc().isAfter(r.kickoffAt.toUtc()) ||
          r.resolvedAt!.toUtc().isAfter(now) ||
          !scorerKeys.add(r.key)) {
        continue;
      }
      scorerVerified++;
      if (r.scored) scorerScored++;
    }
    return GoalVdLinePublicLearningSummary(
      verifiedPredictions: resolved,
      distinctFixtures: fixtureIds.length,
      pendingPredictions: pending,
      verifiedMatchDays: matchDays.length,
      smartBetVerified: smartBet,
      diegoVerified: diego,
      smartBetCorrect: smartBetCorrect,
      diegoCorrect: diegoCorrect,
      scorerVerified: scorerVerified,
      scorerScored: scorerScored,
    );
  }
}

/// Users need reassurance that model performance is checked, not raw audit
/// dashboards, export buttons, token entry or unvalidated percentages.
class GoalVdLinePublicLearningCard extends StatelessWidget {
  const GoalVdLinePublicLearningCard({
    super.key,
    required this.records,
    this.scorerRecords = const [],
    this.asOf,
  });

  final List<SmartBetAnalysisRecord> records;
  final List<SmartBetScorerLearningRecord> scorerRecords;
  /// Injectable cutoff for deterministic tests, defaults to current time.
  final DateTime? asOf;

  Widget _rateColumn({
    required String name,
    required int correct,
    required int verified,
  }) {
    final rate = verified == 0
        ? '—'
        : (100.0 * correct / verified).toStringAsFixed(1) + '%';
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(rate,
              style: const TextStyle(
                color: Colors.greenAccent,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              )),
          ),
          const SizedBox(height: 3),
          Text(name, maxLines: 1,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
          Text(verified == 0 ? 'Nessun dato' : 'n=' + verified.toString(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 10)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = asOf ?? DateTime.now();
    final quality = GoalVdLinePredictionQuality.fromHistory(records, asOf: now);
    final summary = GoalVdLinePublicLearningSummary.fromRecords(
      records, asOf: now, scorerRecords: scorerRecords,
    );
    final hasSample = summary.verifiedPredictions > 0;
    final priced = GoalVdLinePublicLearningSummary.fromRecords(quality.priced, asOf: now);
    final content = Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_outlined, color: Colors.lightBlueAccent),
                SizedBox(width: 9),
                Expanded(
                  child: Text('Qualità e apprendimento',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    )),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Storico prepartita di SmartBet e Diego, comprese le stime senza quota.',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              hasSample
                  ? '${summary.distinctFixtures} partite concluse '
                    'con ${summary.verifiedPredictions} pronostici '
                    'verificati · ${quality.priced.length} con quota sopra 1,20'
                  : 'Campione prepartita verificato non ancora disponibile',
              key: const Key('b57-public-learning-count'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (summary.pendingPredictions > 0)
              Text(
                '${summary.pendingPredictions} previsioni future in osservazione',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            const SizedBox(height: 12),
            const Text('Risultati storici e affidabilità',
              style: TextStyle(color: Colors.white70, fontSize: 12,
                fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('SmartBet e Diego · solo quote sopra 1,20',
              style: TextStyle(color: Colors.white70,fontSize: 12)),
            const SizedBox(height: 4),
            Row(
              key: const Key('b63-home-three-engine-accuracy'),
              children: [
                _rateColumn(name: 'SmartBet',
                  correct: priced.smartBetCorrect,
                  verified: priced.smartBetVerified),
                _rateColumn(name: 'Diego',
                  correct: priced.diegoCorrect,
                  verified: priced.diegoVerified),
                _rateColumn(name: 'Marcatori',
                  correct: summary.scorerScored,
                  verified: summary.scorerVerified),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'I campioni sono diversi. Per i marcatori contiamo separatamente '
              'i giocatori pronosticati che hanno segnato, senza filtro quota.',
              style: TextStyle(color: Colors.white54, fontSize: 10),
            ),
            GoalVdLinePredictionQualityPanel(data:quality,history:records,asOf:now),
            const Text('Classifiche con quota registrata sopra 1,20',
              style: TextStyle(color: Colors.white70,fontSize: 12)),
            GoalVdLineHomeLeagueRankingPanel(
              records: quality.priced,
              asOf: now,
            ),
            GoalVdLineHomeMarketRankingPanel(
              records: quality.priced,
              asOf: now,
            ),
            const SizedBox(height: 8),
            Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
                unselectedWidgetColor: Colors.white60,
              ),
              child: const ExpansionTile(
                key: Key('b77-home-learning-methodology'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.only(bottom: 4),
                dense: true,
                title: Text(
                  'Come vengono calcolati i risultati',
                  style: TextStyle(color: Color(0xFF95D5B2), fontSize: 11),
                ),
                children: [
                  Text(
                    'Le percentuali sui singoli pronostici sono stime, '
                    'non risultati garantiti. Le analisi retrospettive '
                    'non contano come previsioni certificate. '
                    'Le classifiche per campionato usano esclusivamente '
                    'esiti prepartita verificati su questo dispositivo.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    return Card(
      key: const Key('b57-public-learning-card'),
      color: const Color(0xFF1F2937),
      child: LayoutBuilder(builder: (_, bounds) => bounds.hasBoundedHeight
          ? SingleChildScrollView(child:content) : content),
    );
  }
}
