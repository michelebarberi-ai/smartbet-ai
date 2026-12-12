import 'package:flutter/material.dart';

import '../ai/smartbet_rating_candidate.dart';
import '../ai/diego_context_candidate.dart';
import '../ai/goalvdline_autonomous_simulator.dart';
import '../services/goalvdline_meta_candidate.dart';
import '../services/goalvdline_brain_memory.dart';
import '../services/smartbet_analysis_history_store.dart';

/// Local research dashboard. Entry, refresh and resume require the existing
/// owner session check. No controls for promotion or live probability changes.
class GoalVdLineAiLearningCenter extends StatefulWidget {
  final Future<bool> Function() verifySession;
  /// Optional dependency for deterministic widget tests. Production uses
  /// the local ledger and still verifies the owner session before any read.
  final Future<List<BrainMemorySegment>> Function(DateTime)? readInventory;
  const GoalVdLineAiLearningCenter({super.key, required this.verifySession,
    this.readInventory});

  @override
  State<GoalVdLineAiLearningCenter> createState() =>
    _GoalVdLineAiLearningCenterState();
}

class _GoalVdLineAiLearningCenterState extends State<GoalVdLineAiLearningCenter>
    with WidgetsBindingObserver {
  List<BrainMemorySegment>? _rows;
  bool _loading = true, _denied = false, _error = false;
  int _request = 0;
  SmartBetAnalysisEngine _engine = SmartBetAnalysisEngine.smartBet;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _request++;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _load();
    } else {
      _request++;
      setState(() {
        _rows = null;
        _loading = true;
      });
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _rows = null;
      _denied = false;
      _error = false;
    });
    try {
      final verified = await widget.verifySession().timeout(const Duration(seconds: 30));
      if (!mounted || request != _request) return;
      if (!verified) {
        setState(() {
          _denied = true;
          _loading = false;
        });
        return;
      }
      final asOf = DateTime.now().toUtc();
      final rows = await (widget.readInventory?.call(asOf) ??
        BrainMemoryStore.instance.inventory(asOf: asOf))
        .timeout(const Duration(seconds: 15));
      if (!mounted || request != _request) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  static String _name(SmartBetAnalysisEngine engine) => switch (engine) {
    SmartBetAnalysisEngine.smartBet => 'SmartBet AI',
    SmartBetAnalysisEngine.diego => 'Diego AI',
    SmartBetAnalysisEngine.simulator => 'Simulatore AI',
    SmartBetAnalysisEngine.metaAi => 'Meta AI',
  };

  static (String, String, String) _identity(SmartBetAnalysisEngine engine) =>
    switch (engine) {
      SmartBetAnalysisEngine.smartBet => (
        SmartBetRatingCandidate.modelVersion, SmartBetRatingCandidate.parameterVersion,
        'Rating degli avversari e probabilità continue'),
      SmartBetAnalysisEngine.diego => (
        DiegoContextCandidate.modelVersion, DiegoContextCandidate.parameterVersion,
        'Contesto documentato e scenari di riposo'),
      SmartBetAnalysisEngine.simulator => (
        GoalVdLineAutonomousSimulator.modelVersion, GoalVdLineAutonomousSimulator.parameterVersion,
        'Simulazione autonoma per fasi e punteggio'),
      SmartBetAnalysisEngine.metaAi => (
        GoalVdLineMetaCandidate.modelVersion, GoalVdLineMetaCandidate.parameterVersion,
        'Giudizio aggregato, divergenza e astensione'),
    };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF111827),
    appBar: AppBar(title: const Text('AI Learning Center'), actions: [
      IconButton(tooltip: 'Aggiorna e verifica sessione',
        onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator()) :
      _denied ? const Center(child: Text('Sessione non valida. Torna all’area proprietario.')) :
      _error ? const Center(child: Text('Verifica o archivio non disponibile. Dati non modificati.')) :
      _content(),
  );

  Widget _content() {
    final identity = _identity(_engine);
    final rows = _rows!.where((r) => r.engine == _engine).toList();
    final selected = rows.where((r) =>
      r.modelVersion == identity.$1 && r.parameterVersion == identity.$2).toList();
    final count = selected.fold<int>(0, (s, r) => s + r.recorded);
    final resolved = selected.fold<int>(0, (s, r) => s + r.resolved);
    final pending = selected.fold<int>(0, (s, r) => s + r.pending);
    final excluded = selected.fold<int>(0, (s, r) => s + r.excluded);
    final contextual = selected.fold<int>(0, (s, r) => s + r.withContext);
    final abstentions = selected.fold<int>(0, (s, r) => s + r.abstained);
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('EVOLUTION AI • RICERCA',
        style: TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('Archivio locale B92. Modelli candidati non attivi nelle analisi operative. '
        'Nessuna promozione automatica. Lo storico B91 resta separato.'),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in SmartBetAnalysisEngine.values)
          ChoiceChip(label: Text(_name(e)), selected: e == _engine,
            onSelected: (_) => setState(() => _engine = e)),
      ]),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_name(_engine), style: const TextStyle(
            fontWeight: FontWeight.bold, fontSize: 20)),
          Text(identity.$3),
          const SizedBox(height: 8),
          Text('Modello: ${identity.$1}'),
          Text('Parametri: ${identity.$2}'),
          const SizedBox(height: 8),
          Text('Previsioni registrate: $count'),
          Text('Risolte: $resolved • In attesa: $pending • Escluse: $excluded'),
          if (_engine == SmartBetAnalysisEngine.diego)
            Text('Previsioni con contesto documentato: $contextual'),
          if (_engine == SmartBetAnalysisEngine.metaAi)
            Text('Stime esplorative con astensione: $abstentions'),
          const Text('Conteggi di previsioni, non di partite uniche.'),
          const SizedBox(height: 8),
          const Text('Validazione prospettica e apprendimento operativo: non dimostrati.'),
          if (selected.isEmpty)
            const Text('Nessuna esperienza registrata per questa versione.'),
        ],
      ))),
      const SizedBox(height: 12),
      const Text('Esperienze per versione e segmento',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      const Text('Brier e scostamento descrivono il campione, non sono una certificazione.'),
      if (rows.isEmpty) const Padding(padding: EdgeInsets.all(12),
        child: Text('Archivio individuale vuoto. Metriche N/D.')),
      for (final r in rows.take(100))
        Card(child: ListTile(
          title: Text('${r.league} • ${r.market}'),
          subtitle: Text('${r.country} • ${r.modelVersion} / ${r.parameterVersion}\n'
            'Previsioni: ${r.recorded} • Risolte: ${r.resolved} • Giorni: ${r.distinctDays}\n'
            'Evento verificato: ${r.occurred} • In attesa: ${r.pending} • Escluse: ${r.excluded}\n'
            'Brier: ${r.brier?.toStringAsFixed(4) ?? "N/D"} • '
            'Errore medio: ${r.residual == null ? "N/D" : (r.residual! * 100).toStringAsFixed(1) + " pp"}'),
          isThreeLine: true,
        )),
      if (rows.length > 100) const Text('Visualizzati i primi 100 segmenti per numerosità.'),
    ]);
  }
}
