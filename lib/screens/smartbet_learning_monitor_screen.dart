import 'package:flutter/material.dart';

import '../widgets/smartbet_simulation_monitor_panel.dart';
import '../widgets/smartbet_simulation_learning_panel.dart';
import '../widgets/smartbet_league_market_reliability_panel.dart';

import '../services/smartbet_analysis_history_store.dart';
import '../services/goalvdline_fourth_brain_validation_service.dart';
import '../services/goalvdline_four_engine_study.dart';
import '../services/goalvdline_engine_candidate_calibration.dart';
import '../services/goalvdline_native_forecast_study.dart';
import '../services/goalvdline_exact_score_study.dart';
import '../services/smartbet_scorer_learning_service.dart';
import '../services/smartbet_market_intelligence_audit_service.dart';
import '../services/smartbet_paired_calibration_service.dart';
import '../services/smartbet_cross_market_audit_service.dart';
import '../services/smartbet_analysis_comparison_store.dart';
import '../services/smartbet_walk_forward_backtest_service.dart';
import '../services/smartbet_shadow_learning_store.dart';
import '../services/smartbet_shadow_outcome_service.dart';
import '../services/smartbet_learning_gate_service.dart';
import '../services/smartbet_league_market_reliability_service.dart';
import '../services/smartbet_league_market_shadow_service.dart';

class SmartBetLearningMonitorScreen extends StatefulWidget {
  const SmartBetLearningMonitorScreen({super.key});

  @override
  State<SmartBetLearningMonitorScreen> createState() =>
      _SmartBetLearningMonitorScreenState();
}

class _SmartBetLearningMonitorScreenState
    extends State<SmartBetLearningMonitorScreen> {
  final _store = SmartBetAnalysisHistoryStore.instance;

  List<SmartBetAnalysisRecord> _records = [];
  List<GoalVdLineFourEngineSnapshot> _fourEngineSnapshots = [];
  String? _fourEngineError;
  String? _fourEngineLeague;
  String? _fourEngineMarket;
  List<GoalVdLineEngineCandidateReport>? _calibrationCandidates;
  List<GoalVdLineNativeForecast> _nativeForecasts=[];
  List<GoalVdLineNativeSegment>? _nativeSegments;
  String? _nativeError;
  SmartBetAnalysisEngine? _nativeEngine;
  String? _nativeMarket;
  List<GoalVdLineExactScoreSnapshot> _exactSnapshots=[];
  List<GoalVdLineExactScoreReport>? _exactReports;
  List<SmartBetScorerLearningRecord> _scorerRecords=[];
  String? _exactError,_scorerError;
  SmartBetWalkForwardReport? _report;
  SmartBetShadowOutcomeReport? _shadowReport;
  SmartBetLearningGateReport? _gateReport;
  bool _runningShadow = false;
  bool _loading = true;
  bool _running = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _report = null;
      _shadowReport = null;
      _gateReport = null;
    });

    try {
      await _store.initialize();
      await SmartBetAnalysisComparisonStore.instance.initialize();
      List<GoalVdLineFourEngineSnapshot> snapshots = [];
      String? studyError;
      try {
        snapshots = await GoalVdLineFourEngineStudy.instance.read();
      } catch (_) {
        studyError = 'Archivio confronto non leggibile; dati conservati.';
      }
      List<GoalVdLineNativeForecast> native=[];
      String? nativeError;
      try { native=await GoalVdLineNativeForecastStudy.instance.read(); }
      catch (_) { nativeError='Archivio individuale non leggibile; dati conservati.'; }
      List<GoalVdLineExactScoreSnapshot> exact=[];
      List<SmartBetScorerLearningRecord> scorers=[];
      String? exactError,scorerError;
      try{exact=await GoalVdLineExactScoreStudy.instance.read();}
      catch(_){exactError='Archivio risultati esatti non leggibile.';}
      try{
        final scorerStore=SmartBetScorerLearningStore();
        await scorerStore.initialize();
        scorers=scorerStore.records;
      }catch(_){scorerError='Archivio marcatori non leggibile.';}
      if (!mounted) return;
      setState(() {
        _exactSnapshots=exact;
        _exactReports=null;
        _scorerRecords=scorers;
        _exactError=exactError;
        _scorerError=scorerError;
        _nativeForecasts=native;
        _nativeError=nativeError;
        _nativeSegments=null;
        _nativeEngine=null;
        _nativeMarket=null;
        _records = _store.records;
        _fourEngineSnapshots = snapshots;
        _fourEngineError = studyError;
        _fourEngineLeague = null;
        _fourEngineMarket = null;
        _calibrationCandidates = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _runShadowComparison() async {
    if (_runningShadow) return;

    setState(() {
      _runningShadow = true;
      _error = null;
    });

    try {
      await _store.initialize();

      final shadow = SmartBetShadowLearningStore.instance;
      await shadow.initialize();

      final history = _store.records;

      final report = const SmartBetShadowOutcomeService().evaluate(
        history: history,
        predictions: shadow.predictions,
      );

      if (!mounted) return;

      final gateReport = const SmartBetLearningGateService().evaluate(
        report,
        asOf: DateTime.now().toUtc(),
      );

      setState(() {
        _records = history;
        _shadowReport = report;
        _gateReport = gateReport;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _runningShadow = false);
      }
    }
  }

  Future<void> _runBacktest() async {
    setState(() => _running = true);

    // Consente alla schermata di mostrare il caricamento.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    try {
      final report = const SmartBetWalkForwardBacktestService().evaluate(
        _records,
      );

      if (!mounted) return;
      setState(() => _report = report);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _running = false);
      }
    }
  }

  Widget _marketIntelligenceSection() {
    final report = const MarketIntelligenceAuditService().evaluate(_records);
    final groups = report.groups.toList()
      ..sort((a, b) => b.samples.compareTo(a.samples));

    String pct(double value) => '${(value * 100).toStringAsFixed(1)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Market Intelligence Auditor • SHADOW',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Analisi diagnostica delle probabilità originali. '
          'Solo previsioni precedenti alla partita e risolte; '
          'Diego AI soltanto se qualificato. '
          'Nessuna modifica a pronostici o schedine.',
        ),
        const SizedBox(height: 12),
        Text(
          'Campioni validi: ${report.includedRecords}  •  '
          'Esclusi: ${report.excludedRecords}',
        ),
        const SizedBox(height: 8),
        if (groups.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Non ci sono ancora risultati storici '
              'sufficientemente verificati da visualizzare.',
            ),
          ),
        ...groups.take(12).map((m) {
          final engineLabel = switch (m.engine) {
            SmartBetAnalysisEngine.smartBet => 'SmartBet',
            SmartBetAnalysisEngine.diego => 'Diego AI',
            SmartBetAnalysisEngine.simulator => 'Simulatore',
            SmartBetAnalysisEngine.metaAi => 'Meta AI (SHADOW)',
          };
          final sufficient = m.samples >= 30;

          final gap = m.marketGap == null
              ? 'N/D'
              : '${(m.marketGap! * 100).toStringAsFixed(1)} pp';

          final roi = m.hypotheticalUnitRoi == null
              ? 'N/D'
              : pct(m.hypotheticalUnitRoi!);

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$engineLabel • ${m.market}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${m.samples} previsioni • '
                    '${m.correct} corrette • '
                    '${sufficient ? "Campione da approfondire" : "Campione piccolo"}',
                  ),
                  Text(
                    'Probabilità media: ${pct(m.meanProbability)} • '
                    'Frequenza reale: ${pct(m.observedFrequency)}',
                  ),
                  Text('Brier Score: ${m.brierScore.toStringAsFixed(4)}'),
                  Text(
                    'Quote disponibili: ${m.quotedSamples} • '
                    'Scostamento implicito: $gap',
                  ),
                  Text('ROI teorico su quote registrate: $roi'),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        const Text(
          'La probabilità implicita è grezza, non depurata '
          'dal margine bookmaker. Il ROI è simulato e '
          'non rappresenta guadagni effettivi. '
          'Campioni piccoli non dimostrano affidabilità.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  Widget _crossMarketSection() {
    final report = const SmartBetCrossMarketAuditService().evaluate(
      records: _records,
      links: SmartBetAnalysisComparisonStore.instance.links,
    );

    String pct(double value) => '${(value * 100).toStringAsFixed(1)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Confronto tra mercati differenti • SHADOW',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'SmartBet e Diego AI sulla stessa partita '
          'con mercati differenti. Solo coppie storiche '
          'valide. Nessuna modifica alle schedine.',
        ),
        const SizedBox(height: 12),
        Text(
          'Coppie valide: ${report.totalPairs} • '
          'Partite distinte: ${report.distinctFixtures}',
        ),
        Text(
          'Coppie escluse: ${report.excludedLinks} • '
          'Gruppi: ${report.groups.length}',
        ),
        const SizedBox(height: 10),
        if (report.groups.isEmpty)
          const Text(
            'Nessuna coppia valida con mercati differenti '
            'ancora disponibile.',
          ),
        ...report.groups
            .take(12)
            .map(
              (m) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SmartBet: ${m.smartBetMarket}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('Diego AI: ${m.diegoMarket}'),
                      const SizedBox(height: 8),
                      Text(
                        '${m.pairs} coppie • '
                        '${m.distinctDays} giorni distinti',
                      ),
                      Text(
                        'Accuratezza SmartBet: '
                        '${pct(m.smartBetAccuracy)}',
                      ),
                      Text(
                        'Accuratezza Diego: '
                        '${pct(m.diegoAccuracy)}',
                      ),
                      Text(
                        'Brier SmartBet: '
                        '${m.smartBetBrier.toStringAsFixed(4)}',
                      ),
                      Text(
                        'Brier Diego: '
                        '${m.diegoBrier.toStringAsFixed(4)}',
                      ),
                      const SizedBox(height: 8),
                      Text('Entrambi corretti: ${m.bothCorrect}'),
                      Text(
                        'Solo SmartBet corretto: '
                        '${m.smartBetOnlyCorrect}',
                      ),
                      Text(
                        'Solo Diego corretto: '
                        '${m.diegoOnlyCorrect}',
                      ),
                      Text('Entrambi errati: ${m.bothWrong}'),
                      const SizedBox(height: 8),
                      Text(
                        m.enoughForExploratoryReview
                            ? 'Campione da approfondire'
                            : 'Campione ancora limitato',
                      ),
                    ],
                  ),
                ),
              ),
            ),
        const SizedBox(height: 8),
        const Text(
          'Mercati differenti rappresentano eventi '
          'differenti. I risultati non dimostrano '
          'automaticamente la superiorità di un motore.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  Widget _pairedCalibrationSection() {
    final report = const SmartBetPairedCalibrationService().evaluate(_records);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Confronto omogeneo SmartBet / Diego AI',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Stessa partita, stesso mercato e risultati '
          'verificati. Solo previsioni registrate prima '
          'del calcio d’inizio. Modalità shadow.',
        ),
        const SizedBox(height: 12),
        Text(
          'Coppie valide: ${report.totalPairs} • '
          'Mercati: ${report.markets.length}',
        ),
        if (report.markets.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Nessuna coppia confrontabile disponibile.'),
          ),
        ...report.markets.take(12).map((m) {
          final delta = m.smartBetBrierAdvantage;

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.market,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${m.pairedFixtures} coppie • '
                    '${m.distinctDays} giorni distinti',
                  ),
                  Text(
                    'Brier SmartBet: '
                    '${m.smartBetBrier.toStringAsFixed(4)}',
                  ),
                  Text(
                    'Brier Diego: '
                    '${m.diegoBrier.toStringAsFixed(4)}',
                  ),
                  Text(
                    'Differenza Diego − SmartBet: '
                    '${delta.toStringAsFixed(4)}',
                  ),
                  Text(
                    m.enoughForExploratoryReview
                        ? 'Campione da approfondire'
                        : 'Campione ancora limitato',
                  ),
                ],
              ),
            ),
          );
        }),
        const Text(
          'Un Brier inferiore è migliore sul campione '
          'osservato. La soglia esplorativa non dimostra '
          'superiorità statistica.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  String _number(double? value) =>
      value == null ? 'N/D' : value.toStringAsFixed(4);

  Widget _exactAndScorersStudy() {
    final now=DateTime.now().toUtc();
    final known=_scorerRecords.where((r)=>r.isResolved &&
      r.resolvedAt!.isBefore(now) && r.resolvedAt!.isAfter(r.kickoffAt) &&
      r.predictedAt.isBefore(r.kickoffAt)).toList();
    // Describe the recorded shortlist; don't treat players in the same fixture
    // as independent matches, or claim a bookmaker market has been settled.
    final unique={for(final r in known)r.key:r}.values.toList();
    final fixtures=unique.map((r)=>r.fixtureId).toSet().length;
    final hits=unique.where((r)=>r.scored).length;
    final brier=unique.isEmpty?null:unique.fold<double>(0,(sum,r){
      final d=r.originalProbability-(r.scored?1.0:0.0);return sum+d*d;
    })/unique.length;
    String pct(double p)=>(p*100).toStringAsFixed(1)+'%';
    return Card(child:ExpansionTile(
      title:const Text('Risultati esatti e marcatori'),
      subtitle:const Text('Archivi e metriche separate · ricerca'),
      childrenPadding:const EdgeInsets.all(14),children:[
        Text('Risultati esatti: ${_exactSnapshots.length} distribuzioni archiviate'),
        if(_exactError!=null)Text(_exactError!),
        OutlinedButton(onPressed:_exactError!=null?null:(){
          final reports=GoalVdLineExactScoreStudy.instance.evaluate(
            snapshots:_exactSnapshots,outcomes:_records,asOf:DateTime.now().toUtc());
          setState(()=>_exactReports=reports);
        },child:const Text('Verifica risultati esatti')),
        if(_exactReports!=null)...[
          if(_exactReports!.isEmpty)const Text('Nessuna distribuzione con risultato verificato.'),
          for(final r in _exactReports!.take(30))ListTile(contentPadding:EdgeInsets.zero,
            title:Text('${r.country} · ${r.league} · ${r.source=='xg'?'xG':'Ripiego'}'),
            subtitle:Text('${r.fixtures} partite · prima scelta ${r.topOne} · prime tre ${r.topThree}\n'
              'Frequenze ${pct(r.topOne/r.fixtures)} / ${pct(r.topThree/r.fixtures)}\n'
              'Probabilità medie ${pct(r.expectedTopOne)} / ${pct(r.expectedTopThree)}\n'
              'Log loss ${r.logLoss.toStringAsFixed(3)}')),
          if(_exactReports!.length>30)const Text('Mostrati i 30 segmenti più numerosi.'),
        ],
        const Text('Risultati esatti: valutazione descrittiva della distribuzione originale, non nuova calibrazione.'),
        const Divider(),
        Text('Marcatori individuali: ${_scorerRecords.length} stime registrate'),
        if(_scorerError!=null)Text(_scorerError!),
        Text('${unique.length} esiti giocatore verificati · $fixtures partite distinte'),
        if(unique.isNotEmpty)Text('Gol osservati: $hits · frequenza ${pct(hits/unique.length)} · Brier ${brier!.toStringAsFixed(4)}'),
        const Text('Solo giocatore singolo nei tempi regolamentari; nessuna verifica di mercati con sostituti o supplementari. '
          'Giocatori della stessa partita non sono osservazioni indipendenti. '
          'La calibrazione opzionale continua a usare partite distinte e cutoff temporale.'),
      ]));
  }

  Widget _nativeStudy() {
    final reports=_nativeSegments;
    const names={SmartBetAnalysisEngine.smartBet:'SmartBet',
      SmartBetAnalysisEngine.diego:'Diego',SmartBetAnalysisEngine.simulator:'Simulatore',
      SmartBetAnalysisEngine.metaAi:'Meta'};
    final markets=reports?.map((r)=>r.market).toSet().toList()??<String>[];
    markets.sort();
    final filtered=reports?.where((r)=>(_nativeEngine==null||r.engine==_nativeEngine)&&
      (_nativeMarket==null||r.market==_nativeMarket)).toList()??<GoalVdLineNativeSegment>[];
    String pct(double p)=>(p*100).toStringAsFixed(1)+'%';
    return Card(child:ExpansionTile(
      title:const Text('Apprendimento individuale dei motori'),
      subtitle:Text('${_nativeForecasts.length} stime originali B85'),
      childrenPadding:const EdgeInsets.all(14),children:[
        const Text('Ogni motore è valutato anche senza gli altri. Solo esiti FT verificati. '
          'Archivio distinto dalle selezioni ufficiali; non confrontare direttamente '
          'motori con campioni diversi. Le correzioni sono sperimentali.'),
        if(_nativeError!=null)Text(_nativeError!),
        for(final e in names.entries) Text('${e.value}: ${_nativeForecasts.where((f)=>f.engine==e.key).length} stime'),
        OutlinedButton(onPressed:_nativeError!=null?null:(){
          final r=GoalVdLineNativeForecastStudy.instance.evaluate(
            forecasts:_nativeForecasts,outcomes:_records,asOf:DateTime.now().toUtc());
          setState((){_nativeSegments=r;_nativeEngine=null;_nativeMarket=null;});
        },child:const Text('Valuta previsioni individuali')),
        if(reports!=null)...[
          if(reports.isEmpty)const Text('Nessuna previsione con esito verificato.'),
          DropdownButtonFormField<SmartBetAnalysisEngine>(
            initialValue:_nativeEngine,decoration:const InputDecoration(labelText:'Motore'),
            items:[const DropdownMenuItem<SmartBetAnalysisEngine>(value:null,child:Text('Tutti')),
              for(final e in names.entries)DropdownMenuItem(value:e.key,child:Text(e.value))],
            onChanged:(v)=>setState(()=>_nativeEngine=v)),
          DropdownButtonFormField<String>(initialValue:_nativeMarket,
            decoration:const InputDecoration(labelText:'Mercato'),
            items:[const DropdownMenuItem<String>(value:null,child:Text('Tutti')),
              for(final market in markets)DropdownMenuItem(value:market,child:Text(market))],
            onChanged:(v)=>setState(()=>_nativeMarket=v)),
          for(final r in filtered.take(30))ListTile(contentPadding:EdgeInsets.zero,
            title:Text('${names[r.engine]} · ${r.country} · ${r.league} · ${r.market}'),
            subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('${r.settled} partite · Brier ${r.brier.toStringAsFixed(4)}'),
              Text('Media ${pct(r.mean)} · frequenza ${pct(r.frequency)}'),
              Text('Training ${r.training} · test ${r.validation}'),
              if(r.correction==null)const Text('Campione insufficiente per correzione')
              else Text('Brier test ${r.baselineTestBrier!.toStringAsFixed(4)} → '
                '${r.candidateTestBrier!.toStringAsFixed(4)} · candidato'),
              Text(r.provenance,style:const TextStyle(fontSize:10)),
            ])),
          if(filtered.length>30)const Text('Filtra per motore e mercato per altri segmenti.'),
        ],
      ]));
  }

  Widget _candidateStudy() {
    final reports=_calibrationCandidates;
    const names=['SmartBet base','Diego base','Simulatore','Meta AI'];
    return Card(child:ExpansionTile(
      title:const Text('Apprendimento candidato · 4 motori'),
      subtitle:const Text('Confronto temporale fuori campione · solo ricerca'),
      childrenPadding:const EdgeInsets.all(14),children:[
        const Text('Correzione separata per motore, campionato e mercato. '
          'Minimo 100 partite/30 giorni di addestramento e 50/15 di verifica. '
          'Nessuna modifica alle previsioni ufficiali.'),
        OutlinedButton(onPressed:(){
          final now=DateTime.now().toUtc();
          final rows=GoalVdLineFourEngineStudy.instance.matched(
            snapshots:_fourEngineSnapshots,outcomes:_records,asOf:now);
          final next=const GoalVdLineEngineCandidateCalibration().evaluate(rows,asOf:now);
          setState(()=>_calibrationCandidates=next);
        },child:const Text('Verifica correzioni candidate')),
        if(reports!=null)...[
          Text('Segmenti: '+reports.length.toString()+' · campione sufficiente: '+
            reports.where((r)=>r.enough).length.toString()),
          for(final r in reports.take(30)) ListTile(
            contentPadding:EdgeInsets.zero,
            title:Text(r.country+' · '+r.league+' · '+r.market),
            subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Training '+r.training.toString()+' / test '+r.validation.toString()),
              if(!r.enough) const Text('Campione insufficiente')
              else for(var i=0;i<4;i++) Text(names[i]+': Brier '+
                r.baselineBrier![i].toStringAsFixed(4)+' → '+
                r.candidateBrier![i].toStringAsFixed(4)+' · correzione '+
                (r.adjustments![i]*100).toStringAsFixed(1)+' punti'),
            ])),
          const Text('Un miglioramento su questo campione non dimostra superiorità stabile. '
            'Nessuna promozione automatica.'),
        ],
      ]));
  }

  Widget _fourEngineStudy() {
    final report = GoalVdLineFourEngineStudy.instance.evaluate(
      snapshots: _fourEngineSnapshots, outcomes: _records, asOf: DateTime.now());
    String leagueKey(GoalVdLineFourEngineSegment s) => '${s.country} · ${s.league}';
    final leagues = report.map(leagueKey).toSet().toList()..sort();
    final markets = report.map((s) => s.market).toSet().toList()..sort();
    final filtered = report.where((s) =>
      (_fourEngineLeague == null || leagueKey(s) == _fourEngineLeague) &&
      (_fourEngineMarket == null || s.market == _fourEngineMarket)).toList();
    const names = ['SmartBet base', 'Diego base', 'Simulatore', 'Meta AI'];
    return Card(
      child: ExpansionTile(
        key: const Key('b84-four-engine-history'),
        title: const Text('Confronto storico dei quattro motori'),
        subtitle: Text('${_fourEngineSnapshots.length} confronti salvati · ${report.length} segmenti verificati'),
        childrenPadding: const EdgeInsets.all(14),
        children: [
          const Text('Stessa partita, stesso mercato, stessa previsione pre-match. '
              'Il Simulatore condivide gli input; Brier più basso indica minore errore storico. '
              'Lo studio è separato dalle selezioni ufficiali.'),
          if (_fourEngineError != null) Text(_fourEngineError!),
          if (report.isEmpty)
            const Text('In attesa di partite con quattro stime e risultati verificati.')
          else ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _fourEngineLeague,
              decoration: const InputDecoration(labelText: 'Campionato'),
              items: [
                const DropdownMenuItem<String>(value: null, child: Text('Tutti')),
                for (final l in leagues) DropdownMenuItem(value: l, child: Text(l, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _fourEngineLeague = v),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _fourEngineMarket,
              decoration: const InputDecoration(labelText: 'Mercato'),
              items: [
                const DropdownMenuItem<String>(value: null, child: Text('Tutti')),
                for (final m in markets) DropdownMenuItem(value: m, child: Text(m)),
              ],
              onChanged: (v) => setState(() => _fourEngineMarket = v),
            ),
            for (final s in filtered.take(30)) ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${leagueKey(s)} · ${s.market}'),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s.fixtures} partite · ${s.days} giornate · esito osservato ${(s.observedFrequency * 100).toStringAsFixed(1)}%'),
                for (var i = 0; i < names.length; i++)
                  Text('${names[i]}: Brier ${s.brier[i].toStringAsFixed(3)} · media ${(s.meanProbability[i] * 100).toStringAsFixed(1)}%'),
                Text(s.researchSample ? 'Campione esplorativo' : 'Campione insufficiente per confronto affidabile'),
              ]),
            ),
            if (filtered.length > 30) const Text('Filtra per campionato e mercato per consultare gli altri segmenti.'),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metaAudit = const GoalVdLineFourthBrainValidationService().evaluate(
      history: _records, asOf: DateTime.now().toUtc(),
    );
    final completed = _records
        .where(
          (r) =>
              r.prospectiveEligible &&
              (r.status == SmartBetAnalysisStatus.correct ||
                  r.status == SmartBetAnalysisStatus.wrong),
        )
        .toList();

    final correct = completed
        .where((r) => r.status == SmartBetAnalysisStatus.correct)
        .length;

    final accuracy = completed.isEmpty
        ? null
        : correct / completed.length * 100;

    final resolved = completed.where((r) => r.resolvedAt != null).length;

    final markets = <String, List<int>>{};

    for (final r in completed) {
      final key = '${r.engine.name} | ${normalizeAnalysisMarket(r.market)}';
      final values = markets.putIfAbsent(key, () => [0, 0]);
      values[0]++;
      if (r.status == SmartBetAnalysisStatus.correct) {
        values[1]++;
      }
    }

    final rankedMarkets = markets.entries.toList()
      ..sort((a, b) => b.value[0].compareTo(a.value[0]));

    Widget metric(String title, String value) => Card(
      child: ListTile(
        title: Text(title),
        trailing: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartBet Learning Monitor'),
        actions: [
          IconButton(
            tooltip: 'Aggiorna dati locali',
            onPressed: _running ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Diagnostica locale - modalità sperimentale',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),

                metric('Analisi registrate', '${_records.length}'),
                metric('Previsioni concluse', '${completed.length}'),
                metric('Previsioni corrette', '$correct'),
                metric(
                  'Accuratezza storica',
                  accuracy == null ? 'N/D' : '${accuracy.toStringAsFixed(1)}%',
                ),
                metric('Esiti con resolvedAt', '$resolved'),
                const SizedBox(height: 12),
                SmartBetLeagueMarketReliabilityPanel(
                  report: const SmartBetLeagueMarketReliabilityService()
                      .evaluate(records: _records, asOf: DateTime.now().toUtc()),
                  shadowReport: const SmartBetLeagueMarketShadowService()
                      .evaluate(records: _records, asOf: DateTime.now().toUtc()),
                ),

                const SizedBox(height: 18),
                const Text(
                  'Prestazioni per mercato',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),

                if (rankedMarkets.isEmpty)
                  const Text('Nessun risultato disponibile.'),

                ...rankedMarkets.take(15).map((entry) {
                  final total = entry.value[0];
                  final wins = entry.value[1];
                  final rate = wins / total * 100;

                  return ListTile(
                    title: Text(entry.key),
                    subtitle: Text('$wins corretti su $total'),
                    trailing: Text('${rate.toStringAsFixed(1)}%'),
                  );
                }),

                const Divider(height: 32),
                const Text(
                  'Backtest cronologico P11',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Confronta le probabilità originali e calibrate '
                  'utilizzando soltanto risultati storicamente '
                  'disponibili. Non modifica le schedine.',
                ),
                const SizedBox(height: 12),

                FilledButton(
                  onPressed: _running ? null : _runBacktest,
                  child: Text(_running ? 'Elaborazione...' : 'Esegui backtest'),
                ),

                if (_running) const LinearProgressIndicator(),

                if (_report != null) ...[
                  const SizedBox(height: 12),
                  metric('Pronostici valutati', '${_report!.evaluatedRecords}'),
                  metric(
                    'Pronostici ricalibrati',
                    '${_report!.adjustedRecords}',
                  ),
                  metric(
                    'Brier originale - totale',
                    _number(_report!.originalBrier),
                  ),
                  metric(
                    'Brier calibrato - totale',
                    _number(_report!.calibratedBrier),
                  ),
                  metric(
                    'Brier originale - ricalibrati',
                    _number(_report!.originalBrierAdjusted),
                  ),
                  metric(
                    'Brier calibrato - ricalibrati',
                    _number(_report!.calibratedBrierAdjusted),
                  ),
                  metric(
                    'Miglioramento Brier',
                    _number(_report!.brierImprovement),
                  ),
                  const Text(
                    'Miglioramento positivo = errore Brier minore. '
                    'I valori non dimostrano da soli un vantaggio '
                    'statisticamente significativo.',
                  ),
                ],

                const SmartBetSimulationMonitorPanel(),
                const SmartBetSimulationLearningPanel(),
                _fourEngineStudy(),
                _candidateStudy(),
                _nativeStudy(),
                _exactAndScorersStudy(),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Meta AI — verifica comparativa SHADOW',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        const Text('Confronto sugli stessi mercati e partite '
                            'con esiti verificati. Ogni partita pesa una sola volta.'),
                        Text('Confronti: ${metaAudit.completeTriplets} · '
                            'Partite distinte: ${metaAudit.distinctFixtures} · '
                            'Giornate: ${metaAudit.distinctMatchDays}'),
                        Text('SmartBet Brier: ${_number(metaAudit.smartBetBrier)}'),
                        Text('Diego Brier: ${_number(metaAudit.diegoBrier)}'),
                        Text('Meta Brier: ${_number(metaAudit.metaBrier)}'),
                        Text('Esclusi: ${metaAudit.rejected} · '
                            'Conflitti: ${metaAudit.conflicts}'),
                        Text(metaAudit.researchSample
                            ? 'Copertura minima raggiunta; non è una prova '
                                'di superiorità futura.'
                            : 'Campione di partite distinte insufficiente.'),
                        const Text('Solo diagnostica. Nessuna modifica '
                            'alle probabilità ufficiali o alle schedine.'),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 32),
                const Divider(height: 32),
                _marketIntelligenceSection(),
                const Divider(height: 32),
                _pairedCalibrationSection(),
                const Divider(height: 32),
                _crossMarketSection(),
                const Divider(height: 32),
                const Text(
                  'Apprendimento reale P13',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Confronta le previsioni originali con quelle '
                  'adattive salvate prima delle partite. '
                  'Utilizza soltanto risultati verificati.',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _runningShadow ? null : _runShadowComparison,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(
                    _runningShadow
                        ? 'Verifica in corso...'
                        : 'Confronta risultati reali',
                  ),
                ),
                if (_shadowReport != null) ...[
                  const SizedBox(height: 12),
                  metric(
                    'Previsioni verificate',
                    '${_shadowReport!.overall.evaluated}',
                  ),
                  metric(
                    'Previsioni ricalibrate',
                    '${_shadowReport!.overall.adjusted}',
                  ),
                  metric(
                    'Correzioni migliorative',
                    '${_shadowReport!.overall.improved}',
                  ),
                  metric(
                    'Correzioni peggiorative',
                    '${_shadowReport!.overall.worsened}',
                  ),
                  metric(
                    'Brier originale',
                    _number(_shadowReport!.overall.originalBrier),
                  ),
                  metric(
                    'Brier adattivo',
                    _number(_shadowReport!.overall.calibratedBrier),
                  ),
                  metric(
                    'Miglioramento totale',
                    _number(_shadowReport!.overall.improvement),
                  ),
                  metric(
                    'Miglioramento sui ricalibrati',
                    _number(_shadowReport!.overall.adjustedImprovement),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Un miglioramento positivo indica un '
                    'Brier Score inferiore. Servono molti '
                    'risultati indipendenti per giudicare '
                    'affidabile una correzione.',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Confronto per motore',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ..._shadowReport!.byEngine.entries.map(
                    (entry) => metric(
                      entry.key,
                      '${entry.value.evaluated} analisi | '
                      'Brier ${_number(entry.value.originalBrier)}'
                      ' → ${_number(entry.value.calibratedBrier)}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Confronto per mercato',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ..._shadowReport!.byMarket.entries
                      .take(15)
                      .map(
                        (entry) => metric(
                          entry.key,
                          '${entry.value.evaluated} analisi | '
                          'Δ ${_number(entry.value.improvement)}',
                        ),
                      ),
                ],

                if (_gateReport != null) ...[
                  const Divider(height: 32),
                  const Text(
                    'Learning Gate P14',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Valuta se le correzioni storiche '
                    'sono abbastanza stabili per una '
                    'sperimentazione controllata. '
                    'Non modifica le schedine.',
                  ),
                  const SizedBox(height: 12),

                  metric(
                    'Mercati candidati al trial',
                    '\${_gateReport!.eligibleMarkets}',
                  ),

                  if (_gateReport!.decisions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Nessuna correzione con risultati '
                        'sufficienti per essere valutata.',
                      ),
                    ),

                  ..._gateReport!.decisions.take(20).map((decision) {
                    final status = switch (decision.status) {
                      SmartBetLearningGateStatus.insufficientData =>
                        'Dati insufficienti',
                      SmartBetLearningGateStatus.inconsistentImprovement =>
                        'Miglioramento non stabile',
                      SmartBetLearningGateStatus.eligibleForTrial =>
                        'Candidato al trial - non attivo',
                    };

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '\${decision.engine} | '
                              '\${decision.market}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(status),
                            const SizedBox(height: 6),
                            Text(
                              '\${decision.adjustedSamples} '
                              'previsioni ricalibrate | '
                              '\${decision.distinctDays} giorni',
                            ),
                            Text(
                              'Miglioramento Brier: '
                              '\${_number(decision.overallImprovement)}',
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],

                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SelectableText(
                      'Errore: $_error',
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
    );
  }
}
