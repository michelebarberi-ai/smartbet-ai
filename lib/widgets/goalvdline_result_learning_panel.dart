import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/goalvdline_result_learning.dart';
import '../services/goalvdline_rome_day_window.dart';
import '../services/smartbet_analysis_history_store.dart';
import '../services/smartbet_simulation_shadow_store.dart';

typedef _Input = ({
  List<SmartBetAnalysisRecord> history,
  List<SmartBetSimulationShadowSnapshot> snapshots,
  DateTime asOf,
  bool common,
});

List<GoalVdLineResultReport> _evaluate(_Input input) =>
    GoalVdLineResultLearning.evaluate(
      history: input.history,
      snapshots: input.snapshots,
      cutoff: GoalVdLineRomeDayWindow.monthStart(input.asOf),
      asOf: input.asOf,
      commonFixtures: input.common,
    );

/// Deferred until expanded, with no network calls or automatic promotion.
class GoalVdLineResultLearningPanel extends StatefulWidget {
  const GoalVdLineResultLearningPanel({
    super.key,
    required this.history,
    required this.asOf,
  });
  final List<SmartBetAnalysisRecord> history;
  final DateTime asOf;
  @override
  State<GoalVdLineResultLearningPanel> createState() => _ResultPanelState();
}

class _ResultPanelState extends State<GoalVdLineResultLearningPanel> {
  static const _label = TextStyle(
    color: Colors.white70,
    fontSize: 13,
    height: 1.45,
  );
  static const _title = TextStyle(
    color: Color(0xFF92E6BC),
    fontWeight: FontWeight.w700,
    fontSize: 14,
  );
  static const _names = ['SmartBet', 'Diego', 'Simulatore', 'Meta'];
  bool _common = true;
  Future<List<GoalVdLineResultReport>>? _report;
  static Future<List<GoalVdLineResultReport>> _load(
    List<SmartBetAnalysisRecord> history,
    DateTime asOf,
    bool common,
  ) async {
    final store = SmartBetSimulationShadowStore.instance;
    await store.initialize();
    final input = (
      history: history,
      snapshots: store.snapshots,
      asOf: asOf,
      common: common,
    );
    if (history.isEmpty) return _evaluate(input);
    return compute(_evaluate, input);
  }

  void _refresh(bool open, bool common) {
    setState(() {
      _common = common;
      _report = open ? _load(widget.history, widget.asOf, common) : null;
    });
  }

  String _format(double p) => p.toStringAsFixed(4).replaceAll('.', ',');
  Widget _row(GoalVdLineResultReport report) {
    final a = report.original, b = report.candidate;
    final n = report.recordedTrial.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: Colors.white12),
        Text(_names[report.engine.index], style: _title),
        Text(
          '${report.training} partite per imparare · ${report.available} per la verifica',
          style: _label,
        ),
        if (report.training < GoalVdLineResultLearning.minTraining)
          const Text('Servono almeno 100 partite precedenti.', style: _label)
        else if (a.count == 0)
          const Text('In attesa di nuove partite concluse.', style: _label)
        else ...[
          Text(
            'Segni corretti su ${a.count} partite     ${a.hits} → ${b.hits}',
            style: _label,
          ),
          Text(
            'Errori corretti  ${report.fixed} · Nuovi errori  ${report.introduced}',
            style: _label,
          ),
          Text(
            'Pareggi reali  ${report.draws} · Attesi  ${a.expectedDraws.round()} → ${b.expectedDraws.round()}\n'
            'X come primo segno  ${a.drawChoices} → ${b.drawChoices}',
            style: _label,
          ),
          Text(
            'Errore Brier     ${_format(a.brier)} → ${_format(b.brier)}',
            style: _label,
          ),
          Text(
            report.consistent
                ? 'Risultato da confermare su nuove partite.'
                : 'Miglioramento stabile ancora da verificare.',
            style: _label,
          ),
        ],
        if (report.engine == SmartBetAnalysisEngine.smartBet) ...[
          const SizedBox(height: 8),
          const Text('Prova separata con i gol attesi', style: _title),
          Text(
            n == 0
                ? 'In attesa di esiti per le nuove previsioni salvate prima della partita.'
                : 'Segni corretti su $n partite     ${report.recordedOriginal.hits} → ${report.recordedTrial.hits}\n'
                      'Errore Brier     ${_format(report.recordedOriginal.brier)} → ${_format(report.recordedTrial.brier)}',
            style: _label,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final day = GoalVdLineRomeDayWindow.dates(
      now: widget.asOf,
      windowDays: 1,
    ).single;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      dense: true,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: const Text('Verifica 1X2 dei quattro motori', style: _title),
      onExpansionChanged: (open) => _refresh(open, _common),
      children: [
        if (_report != null) ...[
          Text(
            'Dal 1/${day.month}/${day.year} · Prova sullo storico con i risultati appresi fino al mese precedente. '
            'Confronto fra stima originale e stima corretta. Un errore più basso è migliore.',
            style: _label,
          ),
          const SizedBox(height: 6),
          const Text(
            'Le prove usano i tre segni di ogni gara, indipendentemente dalle quote. Le schedine restano invariate.',
            style: _label,
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Solo partite comuni ai quattro motori',
              style: _label,
            ),
            value: _common,
            onChanged: (value) => _refresh(true, value),
          ),
          if (!_common)
            const Text(
              'Con campioni diversi le percentuali dei motori non sono confrontabili.',
              style: _label,
            ),
          FutureBuilder<List<GoalVdLineResultReport>>(
            future: _report,
            builder: (context, state) {
              if (state.connectionState != ConnectionState.done) {
                return const Text('Confronto in corso…', style: _label);
              }
              if (state.hasError || !state.hasData) {
                return const Text(
                  'Archivio locale non disponibile. Riapri la verifica per riprovare.',
                  style: _label,
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: state.data!.map(_row).toList(),
              );
            },
          ),
        ],
      ],
    );
  }
}
