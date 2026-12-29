import 'package:flutter/material.dart';
import 'goalvdline_result_learning_panel.dart';
import 'smartbet_origin_panel.dart';
import '../services/goalvdline_prediction_quality.dart';
import '../services/goalvdline_quoted_archive.dart';
import '../services/smartbet_analysis_history_store.dart';

class GoalVdLinePredictionQualityPanel extends StatefulWidget {
  const GoalVdLinePredictionQualityPanel({
    super.key,
    required this.data,
    required this.history,
    required this.asOf,
  });
  final GoalVdLinePredictionQuality data;
  final List<SmartBetAnalysisRecord> history;
  final DateTime asOf;
  @override
  State<GoalVdLinePredictionQualityPanel> createState() =>
      _GoalVdLinePredictionQualityPanelState();
}

class _GoalVdLinePredictionQualityPanelState
    extends State<GoalVdLinePredictionQualityPanel> {
  String? _market;
  bool _recent = false;
  List<GoalVdLineQuotedPick>? _picks;
  bool _open = false;
  bool _readFailed = false;
  int _revision = 0;

  Future<void> _toggle(bool open) async {
    final revision = ++_revision;
    setState(() {
      _open = open;
      _readFailed = false;
      _picks = null;
    });
    if (!open) return;
    try {
      final rows = await GoalVdLineQuotedArchive.instance.read();
      if (mounted && revision == _revision) setState(() => _picks = rows);
    } catch (_) {
      if (mounted && revision == _revision) setState(() => _readFailed = true);
    }
  }

  static const _label = TextStyle(color: Colors.white70, fontSize: 12);
  static const _highlight = TextStyle(
    color: Color(0xFF95D5B2),
    fontWeight: FontWeight.w600,
    fontSize: 13,
  );
  static const _names = ['SmartBet', 'Diego', 'Simulatore', 'Meta AI'];

  String _pct(double p) =>
      '${(p * 100).toStringAsFixed(1).replaceAll(".", ",")}%';

  Widget _line(String name, GoalVdLineAccuracy result) {
    final rate = result.hitRate;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rate == null
                ? '$name · in attesa di esiti'
                : '$name · ${result.hits}/${result.count} · ${_pct(rate)}',
            style: _label,
          ),
          if (result.measured > 0)
            Text(
              'Stima media ${_pct(result.expected!)} · esiti ${_pct(result.observed!)} '
              '· Brier ${result.brier!.toStringAsFixed(3).replaceAll(".", ",")}'
              '${result.measured != result.count ? " su ${result.measured}" : ""}',
              style: const TextStyle(color: Colors.white60, fontSize: 11),
            ),
        ],
      ),
    );
  }

  List<Widget> _engine(
    SmartBetAnalysisEngine engine,
    List<SmartBetAnalysisRecord> rows,
  ) {
    final sample = rows.where((r) => r.engine == engine).toList();
    int count(GoalVdLinePriceBand band) =>
        sample.where((r) => GoalVdLinePriceBand.of(r.quotedOdd) == band).length;
    final priced = sample.where(GoalVdLinePredictionQuality.hasPrice).toList();
    final recentStart = widget.asOf.subtract(const Duration(days: 30));
    final prior = recentStart.subtract(const Duration(days: 30));
    final recent = _recent
        ? priced.where((r) => !r.matchDate.isBefore(recentStart))
        : priced;
    final groups = <GoalVdLinePriceBand, GoalVdLineAccuracy>{};
    for (final r in recent) {
      groups
          .putIfAbsent(
            GoalVdLinePriceBand.of(r.quotedOdd),
            GoalVdLineAccuracy.new,
          )
          .add(
            correct: r.status == SmartBetAnalysisStatus.correct,
            probability: r.probability,
          );
    }
    return [
      const Divider(color: Colors.white12),
      Text(_names[engine.index], style: _highlight),
      _line(
        'Tutte le stime nello storico',
        GoalVdLineAccuracy.fromRows(sample),
      ),
      Text(
        'Senza quota ${count(GoalVdLinePriceBand.missing)} · fino a 1,20 ${count(GoalVdLinePriceBand.low)}',
        style: _label,
      ),
      _line(
        _recent
            ? 'Sopra 1,20 negli ultimi 30 giorni'
            : 'Sopra 1,20 nello storico',
        GoalVdLineAccuracy.fromRows(recent),
      ),
      if (_recent)
        _line(
          'Sopra 1,20 nei 30 giorni precedenti',
          GoalVdLineAccuracy.fromRows(
            priced.where(
              (r) =>
                  r.matchDate.isBefore(recentStart) &&
                  !r.matchDate.isBefore(prior),
            ),
          ),
        ),
      for (final band in GoalVdLinePriceBand.values)
        if (groups.containsKey(band)) _line(band.label, groups[band]!),
    ];
  }

  Widget _trial(String? selected) {
    if (_readFailed) {
      return const Text('Confronto locale non disponibile.', style: _label);
    }
    if (_picks == null) {
      return const Text('Lettura dello storico…', style: _label);
    }
    final results = GoalVdLineQuotedResults.evaluate(
      picks: _picks!.where(
        (p) =>
            (selected == null || p.market == selected) &&
            (!_recent ||
                !p.kickoff.isBefore(
                  widget.asOf.subtract(const Duration(days: 30)),
                )),
      ),
      history: widget.history,
      asOf: widget.asOf,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: Colors.white12),
        const Text('Prime scelte con quota dei 4 motori', style: _highlight),
        const Text(
          'Archivio separato da questa versione. Una scelta per partita e motore, '
          'con quota sopra 1,20. I campioni possono essere diversi. Meta combina le altre stime.',
          style: _label,
        ),
        for (final e in results.entries) _line(_names[e.key.index], e.value),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.data.verified;
    final markets = {
      ...all.map((r) => normalizeAnalysisMarket(r.market)),
      ...?_picks?.map((p) => p.market),
    }.toList()..sort();
    final selected = markets.contains(_market) ? _market : null;
    final rows = selected == null
        ? all
        : all
              .where((r) => normalizeAnalysisMarket(r.market) == selected)
              .toList();
    return ExpansionTile(
      key: const Key('prediction-quality-breakdown'),
      tilePadding: EdgeInsets.zero,
      dense: true,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: const Text(
        'Confronta mercati, quote e periodi',
        style: _highlight,
      ),
      onExpansionChanged: _toggle,
      children: [
        if (_open) ...[
          const Text(
            'Confronta stima media ed esiti dello stesso gruppo. '
            'Un Brier più basso indica meno errore. Con pochi casi il confronto è incerto.',
            style: _label,
          ),
          DropdownButton<String>(
            isExpanded: true,
            value: selected ?? '',
            dropdownColor: const Color(0xFF1F2937),
            style: _label,
            key: const Key('quality-market'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Tutti i mercati')),
              for (final m in markets)
                if (m.isNotEmpty) DropdownMenuItem(value: m, child: Text(m)),
            ],
            onChanged: (v) => setState(() => _market = v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Confronta gli ultimi 30 giorni con i 30 precedenti',
              style: _label,
            ),
            value: _recent,
            onChanged: (v) => setState(() => _recent = v),
          ),
          ..._engine(SmartBetAnalysisEngine.smartBet, rows),
          ..._engine(SmartBetAnalysisEngine.diego, rows),
          _trial(selected),
          SmartBetOriginPanel(asOf: widget.asOf),
          GoalVdLineResultLearningPanel(history:widget.history, asOf:widget.asOf),
        ],
      ],
    );
  }
}
