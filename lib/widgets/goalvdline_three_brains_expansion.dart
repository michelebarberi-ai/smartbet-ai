import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../models/match_model.dart';
import '../services/goalvdline_prematch_eligibility.dart';
import 'add_to_personal_coupon_button.dart';
import '../services/dual_engine_analysis_service.dart';
import '../services/goalvdline_third_brain_service.dart';
import '../services/goalvdline_fourth_brain_service.dart';
import '../services/smartbet_analysis_history_store.dart';

/// Scheda diagnostica, chiusa inizialmente, riutilizzata in Schedina
/// e Combinazioni. Il terzo motore si calcola solo all'apertura.
class GoalVdLineThreeBrainsExpansion extends StatefulWidget {
  final int fixtureId;
  final AnalysisResult smartBet;
  final DualEngineAnalysis? dual;
  final String selectedMarket;
  final int? selectedProbability;
  final Widget? auditDetails;
  final MatchModel? match;
  final bool selectionVerified;
  final bool initiallyExpanded;

  const GoalVdLineThreeBrainsExpansion({
    super.key,
    required this.fixtureId,
    required this.smartBet,
    required this.dual,
    required this.selectedMarket,
    this.selectedProbability,
    this.auditDetails,
    this.match,
    this.selectionVerified = true,
    this.initiallyExpanded = false,
  });

  @override
  State<GoalVdLineThreeBrainsExpansion> createState() =>
      _GoalVdLineThreeBrainsExpansionState();
}

class _GoalVdLineThreeBrainsExpansionState
    extends State<GoalVdLineThreeBrainsExpansion> {
  late bool _expanded;
  String? _comparisonMarket;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  String _pct(double value) =>
      '${(value * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

  String _market(String value) => switch (value) {
        'HOME SCORES' => 'Casa segna',
        'AWAY SCORES' => 'Ospite segna',
        'CASA SEGNA' => 'Casa segna',
        'OSPITE SEGNA' => 'Ospite segna',
        _ => value,
      };

  Widget _readout(String title, String detail, {Color color = Colors.white70}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(
            color: Colors.white70, fontSize: 12))),
          const SizedBox(width: 8),
          Text(detail, style: TextStyle(color: color,
            fontWeight: FontWeight.w600, fontSize: 12)),
        ]),
      );

  Widget _note(String message, {Color color = Colors.white54}) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(message, style: TextStyle(color: color, fontSize: 11)));

  Widget _engineCard({
    required int engine, required String name, required Color color,
    required String summary, required String detail,
    required Map<String, double> markets, List<Widget> details = const [],
  }) {
    final match = widget.match;
    final ranked = markets.entries.toList()..sort((a,b) {
      final order = b.value.compareTo(a.value);
      return order != 0 ? order : a.key.compareTo(b.key);
    });
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(12),
        child: ExpansionTile(
        key: Key('b84-engine-$engine'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        collapsedIconColor: color,
        iconColor: color,
        title: Text(name, style: TextStyle(color: color,
          fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text(summary, style: const TextStyle(
          color: Colors.white70, fontSize: 11)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(detail, style: TextStyle(color: color, fontSize: 12,
            fontWeight: FontWeight.bold)),
          const SizedBox(width: 4),
          Icon(Icons.unfold_more, size: 17, color: color),
        ]),
        children: [
          ...details,
          _note(ranked.isEmpty ? 'Nessuna stima disponibile per questo motore.'
              : '${ranked.length} mercati · stime sportive'),
          for (final entry in ranked)
            Row(children: [
              Expanded(child: _readout(_market(entry.key), _pct(entry.value), color: color)),
              if (match != null && match.fixtureId == widget.fixtureId &&
                  GoalVdLinePrematchEligibility.allows(match) &&
                  entry.value.isFinite && entry.value >= 0 && entry.value <= 1)
                AddToPersonalCouponButton(
                  fixtureId: match.fixtureId.toString(),
                  match: '${match.homeTeam} - ${match.awayTeam}',
                  market: entry.key, source: engine >= 3
                    ? '$name · Sperimentale (non calibrata)' : '$name · stima di base',
                  probability: entry.value * 100, country: match.country,
                  league: match.league, kickoffAt: DateTime.tryParse(match.date),
                  compact: true, experimental: engine >= 3, prematchOnly: true,
                ),
            ]),
        ],
        ),
      ),
    );
  }

  Widget _buildContents() {
    final smart = widget.smartBet;
    final dual = widget.dual;
    final candidateDiego = dual?.diego;
    final diego = candidateDiego?.match.fixtureId == widget.fixtureId
        ? candidateDiego : null;
    final smartValid = smart.smartScore > 0;
    final smartProbability = widget.selectedProbability;

    // Non trattenere o usare quote: il ranking è esclusivamente sportivo.
    final simulation = const GoalVdLineThirdBrainService().evaluate(
      smartBet: smart, diego: diego,
    );
    final diegoMarket = dual?.comparison.diegoMarket ?? 'N/D';
    final diegoProbability = diego == null ? null : dual?.comparison.diegoProbability;
    final historicMeta = SmartBetAnalysisHistoryStore.instance
        .recordsForFixture(widget.fixtureId)
        .where((record) =>
            record.engine == SmartBetAnalysisEngine.metaAi &&
            record.prospectiveEligible &&
            record.probability != null)
        .toList()
      ..sort((a, b) => b.probability!.compareTo(a.probability!));
    // Compare the same canonical outcome across the four engines.
    // Recompute the fourth estimate from current parents, never reuse a
    // stored shadow record as a current forecast.
    final selected = normalizeAnalysisMarket(widget.selectedMarket);
    final smartMarkets = GoalVdLineFourthBrainService.smartBetMarkets(smart, expanded: true);
    final diegoMarkets = <String, double>{
      if (diego != null) ...GoalVdLineFourthBrainService.diegoMarkets(diego, expanded: true),
    };
    // Diego's extended catalogue is computed by its own match engine;
    // do not display zero placeholders from an invalid xG grid.
    if (diego != null && diego.expectedHomeGoals.isFinite &&
        diego.expectedAwayGoals.isFinite && diego.expectedHomeGoals > 0 &&
        diego.expectedAwayGoals > 0) {
      for (final item in diego.markets) {
        final market = normalizeAnalysisMarket(item.market);
        final p = item.probability;
        if (p.isFinite && p >= 0 && p <= 1) {
          diegoMarkets.putIfAbsent(market, () => p);
        }
      }
    }
    final simMarkets = <String, double>{
      for (final item in simulation?.markets ?? const <GoalVdLineThirdBrainMarket>[])
        item.market: item.probability,
    };
    if (simMarkets.containsKey('HOME SCORES')) simMarkets['CASA SEGNA'] = simMarkets.remove('HOME SCORES')!;
    if (simMarkets.containsKey('AWAY SCORES')) simMarkets['OSPITE SEGNA'] = simMarkets.remove('AWAY SCORES')!;
    final allMarkets = {selected, ...smartMarkets.keys, ...diegoMarkets.keys, ...simMarkets.keys};
    final comparisonMarket = allMarkets.contains(_comparisonMarket) ? _comparisonMarket! : selected;
    final kickoff = diego == null ? null : DateTime.tryParse(diego.match.date);
    final currentMeta = diego == null || kickoff == null ? null :
        const GoalVdLineFourthBrainService().evaluate(
          fixtureId: widget.fixtureId, country: diego.match.country,
          league: diego.match.league, kickoffAt: kickoff,
          asOf: DateTime.now(), expanded: true,
          smartBet: smartMarkets,
          diego: GoalVdLineFourthBrainService.diegoMarkets(diego, expanded: true),
          simulator: GoalVdLineFourthBrainService.simulatorMarkets(simulation, expanded: true),
          simulatorInputSource: simulation == null ? null :
            simulation.sharesDiegoInputs ? 'diego' : 'smartBet',
          historicalRecords: SmartBetAnalysisHistoryStore.instance.records,
        );
    GoalVdLineFourthBrainForecast? meta;
    for (final forecast in currentMeta?.forecasts ??
        const <GoalVdLineFourthBrainForecast>[]) {
      if (forecast.market == comparisonMarket) {
        meta = forecast;
        break;
      }
    }
    final simulatorSame = simMarkets[comparisonMarket];
    final smartSame = smartMarkets[comparisonMarket];
    final diegoSame = diegoMarkets[comparisonMarket];
    final comparable = [smartSame, diegoSame, simulatorSame]
        .whereType<double>().toList()..sort();
    final spread = comparable.length >= 2
        ? (comparable.last - comparable.first) * 100 : null;
    final metaMarkets = <String, double>{
      for (final forecast in currentMeta?.forecasts ?? const <GoalVdLineFourthBrainForecast>[])
        forecast.market: forecast.probability,
    };
    final bestSimulation = simulation == null || simulation.markets.isEmpty
        ? null : simulation.markets.first;
    final bestMeta = currentMeta == null || currentMeta.forecasts.isEmpty
        ? null : currentMeta.forecasts.first;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _engineCard(
            engine: 1, name: '1° SmartBet AI', color: Colors.greenAccent,
            summary: !smartValid ? 'Dati insufficienti' : widget.selectionVerified
                ? 'Selezione ufficiale · ${_market(selected)}'
                : 'Stima sportiva non verificata · ${_market(selected)}',
            detail: smartValid && smartProbability != null ? '$smartProbability%' : 'N/D',
            markets: smartMarkets,
            details: [_note('Catalogo statistico di base: può differire dalla selezione ufficiale adattata.')],
          ),
          _engineCard(
            engine: 2, name: '2° Diego AI', color: Colors.cyanAccent,
            summary: diego == null ? 'Analisi non disponibile' : 'Selezione · ${_market(diegoMarket)}',
            detail: diegoProbability == null ? 'N/D' : _pct(diegoProbability),
            markets: diegoMarkets,
          ),
          _engineCard(
            engine: 3, name: '3° Simulatore AI', color: Colors.deepPurpleAccent.shade100,
            summary: bestSimulation == null ? 'Dati sui gol attesi insufficienti'
                : 'Prima stima · ${_market(bestSimulation.market)}',
            detail: bestSimulation == null ? 'N/D' : _pct(bestSimulation.probability),
            markets: simMarkets,
            details: [
              if (simulation != null) ...[
                _note('Poisson bivariata · gol attesi ${simulation.homeExpectedGoals.toStringAsFixed(2)} – ${simulation.awayExpectedGoals.toStringAsFixed(2)}'),
                _note('Input condivisi con ${simulation.inputSource}; non indipendente.'),
                _note('Risultati più probabili: ${simulation.likelyScores.map((x) => '${x.label} (${_pct(x.probability)})').join(' · ')}'),
                _note('Sensibilità ±15% sui gol attesi, non intervallo di confidenza.'),
                if (bestSimulation != null)
                  _note('Scenario: ${_pct(bestSimulation.lowerScenario)} – ${_pct(bestSimulation.upperScenario)}'),
              ] else
                _note('Non inventiamo una simulazione quando mancano xG validi.'),
            ],
          ),
          _engineCard(
            engine: 4, name: '4° Meta AI', color: Colors.amberAccent,
            summary: bestMeta == null ? 'Sintesi corrente non disponibile'
                : 'Prima stima · ${_market(bestMeta.market)}',
            detail: bestMeta == null ? 'N/D' : _pct(bestMeta.probability),
            markets: metaMarkets,
            details: [
              _note('Sintesi ponderata: pesi MEI solo con storico sufficiente.'),
              if (diego == null) _note('Diego AI senza dati per questa analisi.'),
              if (diego == null && historicMeta.isNotEmpty)
                _note('Lo storico non viene riutilizzato come previsione corrente.'),
            ],
          ),
          const Divider(color: Colors.white12),
          const Text('Confronto 4 motori · stesso mercato',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
          DropdownButton<String>(
            key: const Key('b83-four-engine-market'),
            isExpanded: true,
            value: comparisonMarket,
            dropdownColor: const Color(0xFF1F2937),
            style: const TextStyle(color: Colors.white, fontSize: 12),
            items: [for (final market in allMarkets)
              DropdownMenuItem(value: market, child: Text(_market(market)))],
            onChanged: (value) => setState(() => _comparisonMarket = value),
          ),
          if (spread != null)
            _readout('Divergenza fra ${comparable.length} stime disponibili',
                '${spread.toStringAsFixed(1).replaceAll('.', ',')} punti'),
          if (comparable.length < 3)
            _note('Confronto parziale: non tutti i motori espongono questo mercato.'),
          if (meta != null)
            _note(meta.evidenceQualified
                ? 'Sintesi Meta: pesi storici esplorativi.'
                : 'Sintesi Meta: pesi base, storico insufficiente.'),
          _note('Concordanza delle stime non equivale ad accuratezza verificata.'),
          _readout('SmartBet · base', smartSame == null ? 'N/D' : _pct(smartSame)),
          _readout('Diego', diegoSame == null ? 'N/D' : _pct(diegoSame)),
          _readout('Simulatore', simulatorSame == null ? 'N/D' : _pct(simulatorSame)),
          _readout('Meta', meta == null ? 'N/D' : _pct(meta.probability)),
          if (comparisonMarket == selected && smartProbability != null &&
              (smartSame == null || (smartSame * 100 - smartProbability).abs() > 0.5))
            _note(widget.selectionVerified
              ? 'Selezione ufficiale SmartBet: $smartProbability% · distinta dalla distribuzione di base.'
              : 'Stima sportiva SmartBet non verificata: $smartProbability% · distinta dalla distribuzione di base.'),
          if (meta != null)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Dettagli della sintesi Meta', style: TextStyle(fontSize: 12, color: Colors.white70)),
              children: [
                _note('Pesi: SmartBet ${_pct(meta.smartBetWeight)} · Diego ${_pct(meta.diegoWeight)} · Simulatore ${_pct(meta.simulatorWeight)}'),
                _note('Scostamento SmartBet/Diego: ${meta.disagreementPoints.toStringAsFixed(1)} punti'
                    '${meta.status == GoalVdLineFourthBrainStatus.divergentShadow ? ' · DIVERGENZA' : ''}', color: Colors.amberAccent),
                _note(meta.evidenceQualified ? 'Pesi storici esplorativi.' : 'Pesi base: storico qualificato non disponibile.'),
              ],
            )
          else _note('N/D: mercato non comune o dati mancanti.'),
          if (widget.auditDetails != null)
            ExpansionTile(
              key: const Key('b84-audit-details'),
              tilePadding: EdgeInsets.zero,
              title: const Text('Auditor e raffronto sportivo',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
              children: [widget.auditDetails!],
            ),
          _note('Simulatore e Meta: stime sperimentali, non calibrate. Nessun effetto sulle selezioni ufficiali.', color: Colors.amberAccent),
          _note('Le quote non entrano nei calcoli sportivi.'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    key: Key('b63-three-brains-${widget.fixtureId}'),
    color: const Color(0xFF111827),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Colors.white12),
    ),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      key: Key('b63-three-brains-tile-${widget.fixtureId}'),
      initiallyExpanded: widget.initiallyExpanded,
      onExpansionChanged: (value) => setState(() => _expanded = value),
      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
      childrenPadding: EdgeInsets.zero,
      title: const Text('Analisi motori AI',
        style: TextStyle(color: Colors.white,
          fontWeight: FontWeight.bold, fontSize: 12)),
      subtitle: const Text('4 motori · Simulatore e Meta AI sperimentali',
        style: TextStyle(color: Colors.white54, fontSize: 10)),
      children: _expanded ? [_buildContents()] : const [],
    ),
  );
}
