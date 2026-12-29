import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../models/match_model.dart';
import '../services/goalvdline_prematch_eligibility.dart';
import '../services/goalvdline_quoted_markets.dart';
import '../services/settings_store.dart';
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
  final double? selectedOdd;
  final String? selectedBookmaker;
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
    this.selectedOdd,
    this.selectedBookmaker,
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

  bool get _pricedOnly => SettingsStore.instance.onlyPlayablePredictions;
  String _odd(MarketPrice p) => p.odd.toStringAsFixed(2).replaceAll('.', ',');

  Widget _engineCard({
    required GoalVdLineQuotedMarkets prices,
    String? officialMarket, double? officialProbability,
    required int engine, required String name, required Color color,
    required String summary, required String detail,
    required Map<String, double> markets, List<Widget> details = const [],
  }) {
    final match = widget.match;
    final pick = engine == 1
        ? (officialMarket == null || officialProbability == null ? null :
          prices.best({officialMarket: officialProbability}, officialMarket: officialMarket))
        : prices.best(markets);
    final headline = markets.isEmpty && detail == 'N/D' && engine != 1 ? summary
        : pick == null ? 'Nessuna selezione idonea'
        : '${_market(pick.market)} · quota ${_odd(pick.price)}';
    final ranked = markets.entries.where((e) => !_pricedOnly || prices.priceFor(e.key) != null).toList()..sort((a,b) {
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
        subtitle: Text(!_pricedOnly && engine == 1 && !widget.selectionVerified
            ? '$headline\n$summary' : headline, style: const TextStyle(
          color: Colors.white70, fontSize: 11)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(pick == null ? '—' : _pct(pick.probability), style: TextStyle(color: color, fontSize: 12,
            fontWeight: FontWeight.bold)),
          const SizedBox(width: 4),
          Icon(Icons.unfold_more, size: 17, color: color),
        ]),
        children: [
          if (!_pricedOnly && (engine != 1 || widget.selectionVerified))
            _note('$summary · $detail'),
          if (pick != null && pick.price.bookmaker?.trim().isNotEmpty == true)
            _note('Quota rilevata presso ${pick.price.bookmaker}'),
          ...details,
          _note(ranked.isEmpty ? (_pricedOnly ? 'Nessun mercato sopra 1,20.' : 'Nessuna stima disponibile per questo motore.')
              : '${ranked.length} mercati · stime sportive'),
          for (final entry in ranked)
            Row(children: [
              Expanded(child: _readout(_market(entry.key),
                prices.priceFor(entry.key) == null ? _pct(entry.value)
                  : '${_pct(entry.value)} · ${_odd(prices.priceFor(entry.key)!)}', color: color)),
              if (match != null && match.fixtureId == widget.fixtureId &&
                  prices.priceFor(entry.key) != null &&
                  GoalVdLinePrematchEligibility.allows(match) &&
                  entry.value.isFinite && entry.value >= 0 && entry.value <= 1)
                AddToPersonalCouponButton(
                  fixtureId: match.fixtureId.toString(),
                  match: '${match.homeTeam} - ${match.awayTeam}',
                  market: entry.key, source: engine >= 3
                    ? '$name · Sperimentale (non calibrata)' : '$name · stima di base',
                  odds: prices.priceFor(entry.key)?.odd,
                  bookmaker: prices.priceFor(entry.key)?.bookmaker,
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


    // A price can filter an estimate only after the sporting calculation.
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
    final smartMarkets = GoalVdLineFourthBrainService.smartBetComparisonMarkets(smart);
    final baseSelected=smartMarkets[selected];
    final localDisplay=!widget.selectionVerified&&widget.selectedProbability==null&&smartValid&&baseSelected!=null&&baseSelected.isFinite&&baseSelected>=0&&baseSelected<=1;
    final smartProbability=widget.selectedProbability??(localDisplay?(baseSelected*100).round():null);
    final diegoMarkets = diego == null ? <String, double>{} :
        GoalVdLineFourthBrainService.diegoComparisonMarkets(diego);
    final simMarkets = GoalVdLineFourthBrainService.simulatorComparisonMarkets(simulation);
    final prices = GoalVdLineQuotedMarkets(
      fixtureId: widget.fixtureId,
      catalogue: diego?.marketOdds,
      explicitMarket: selected, explicitOdd: widget.selectedOdd,
      explicitBookmaker: widget.selectedBookmaker,
    );
    final allMarkets = {selected, ...smartMarkets.keys, ...diegoMarkets.keys, ...simMarkets.keys}
        .where((m) => !_pricedOnly || prices.priceFor(m) != null).toList();
    final comparisonMarket = allMarkets.contains(_comparisonMarket)
        ? _comparisonMarket! : allMarkets.firstOrNull;
    final kickoff = diego == null ? null : DateTime.tryParse(diego.match.date);
    final currentMeta = diego == null || kickoff == null ? null :
        const GoalVdLineFourthBrainService().evaluate(
          fixtureId: widget.fixtureId, country: diego.match.country,
          league: diego.match.league, kickoffAt: kickoff,
          asOf: DateTime.now(), expanded: true, nativeComparison: true,
          smartBet: smartMarkets,
          diego: diegoMarkets,
          simulator: simMarkets,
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
          _note('Quota sopra 1,20 sullo stesso mercato. SmartBet mantiene la scelta verificata. '
            'Gli altri motori mostrano la stima più alta dal 65% tra i mercati quotati.'),
          _engineCard(
            prices: prices,
            officialMarket: widget.selectionVerified && smartValid && !smart.hasSportsAuditVeto ? selected : null,
            officialProbability: smartProbability == null ? null : smartProbability / 100,
            engine: 1, name: '1° SmartBet AI', color: Colors.greenAccent,
            summary: !smartValid ? 'Dati insufficienti' : widget.selectionVerified
                ? 'Stima SmartBet · ${_market(selected)}'
                : localDisplay?'Stima statistica di base · ${_market(selected)} · non verificata'
                : 'Stima sportiva non verificata · ${_market(selected)}',
            detail: smartValid && smartProbability != null ? '$smartProbability%' : 'N/D',
            markets: smartMarkets,
            details: [
              _note('Origine 1X2 · ${smart.origin.description}'),
              if (smart.origin.dataDescription.isNotEmpty)
                _note(smart.origin.dataDescription),
              _note('Catalogo statistico di base: può differire dalla selezione ufficiale adattata.'),
              if(!widget.selectionVerified)_note(smart.hasSportsAuditVeto?'Auditor: selezione non approvata.':'Validazione sportiva non disponibile o non eseguita.')],
          ),
          _engineCard(
            prices: prices, engine: 2, name: '2° Diego AI', color: Colors.cyanAccent,
            summary: diego == null ? 'Analisi non disponibile' : 'Stima sportiva · ${_market(diegoMarket)}',
            detail: diegoProbability == null ? 'N/D' : _pct(diegoProbability),
            markets: diegoMarkets,
          ),
          _engineCard(
            prices: prices, engine: 3, name: '3° Simulatore AI', color: Colors.deepPurpleAccent.shade100,
            summary: bestSimulation == null ? 'Dati sui gol attesi insufficienti'
                : 'Stima sportiva · ${_market(bestSimulation.market)}',
            detail: bestSimulation == null ? 'N/D' : _pct(bestSimulation.probability),
            markets: simMarkets,
            details: [
              if (simulation != null) ...[
                _note('Poisson bivariata · gol attesi ${simulation.homeExpectedGoals.toStringAsFixed(2)} – ${simulation.awayExpectedGoals.toStringAsFixed(2)}'),
                _note('Il simulatore usa i dati di ${simulation.inputSource}.'),
                _note('Risultati più probabili: ${simulation.likelyScores.map((x) => '${x.label} (${_pct(x.probability)})').join(' · ')}'),
                _note('Sensibilità ±15% sui gol attesi, non intervallo di confidenza.'),
                if (!_pricedOnly && bestSimulation != null)
                  _note('Scenario: ${_pct(bestSimulation.lowerScenario)} – ${_pct(bestSimulation.upperScenario)}'),
              ] else
                _note('Non inventiamo una simulazione quando mancano xG validi.'),
            ],
          ),
          _engineCard(
            prices: prices, engine: 4, name: '4° Meta AI', color: Colors.amberAccent,
            summary: bestMeta == null ? 'Sintesi corrente non disponibile'
                : 'Stima sportiva · ${_market(bestMeta.market)}',
            detail: bestMeta == null ? 'N/D' : _pct(bestMeta.probability),
            markets: metaMarkets,
            details: [
              _note('Meta combina i motori precedenti. Il suo accordo non è una conferma indipendente.'),
              if (diego == null) _note('Diego AI senza dati per questa analisi.'),
              if (diego == null && historicMeta.isNotEmpty)
                _note('Lo storico non viene riutilizzato come previsione corrente.'),
            ],
          ),
          const Divider(color: Colors.white12),
          if (comparisonMarket != null) ...[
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
          ] else
            _note('Confronto non disponibile con il filtro attuale.'),
          if (!_pricedOnly && widget.auditDetails != null)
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
      children: _expanded ? [ListenableBuilder(
        listenable: SettingsStore.instance,
        builder: (_, _) => _buildContents(),
      )] : const [],
    ),
  );
}
