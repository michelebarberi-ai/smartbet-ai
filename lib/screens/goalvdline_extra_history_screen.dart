import 'package:flutter/material.dart';
import 'goalvdline_event_study_screen.dart';

import '../services/goalvdline_extra_observation_store.dart';
import '../services/goalvdline_extra_temporal_validation.dart';

/// Descriptive local evidence only. No ranking or market recommendations.
class GoalVdLineExtraHistoryScreen extends StatefulWidget {
  const GoalVdLineExtraHistoryScreen({super.key});

  @override
  State<GoalVdLineExtraHistoryScreen> createState() =>
      _GoalVdLineExtraHistoryScreenState();
}

class _GoalVdLineExtraHistoryScreenState
    extends State<GoalVdLineExtraHistoryScreen> {
  late Future<List<GoalVdLineExtraObservation>> _records;
  bool _checking = false;
  String? _message;
  String? _market;
  int? _leagueId;
  String _version = GoalVdLineExtraObservation.modelVersion;

  @override
  void initState() {
    super.initState();
    _records = GoalVdLineExtraObservationStore.instance.read();
  }

  Future<void> _refresh() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _message = null;
    });
    try {
      final count = await GoalVdLineExtraObservationStore.instance.resolvePending(includeEventDetails: true);
      if (!mounted) return;
      setState(() {
        _records = GoalVdLineExtraObservationStore.instance.read();
        _message = '$count osservazioni verificate. Gli esiti non disponibili '
            'restano in attesa.';
      });
    } catch (_) {
      if (mounted) setState(() => _message =
          'Verifica non completata. I dati locali restano intatti.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  String _percent(double? value) => value == null
      ? 'N/D' : '${(value * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Storico mercati sperimentali')),
    body: FutureBuilder<List<GoalVdLineExtraObservation>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text(
            'Archivio non leggibile. Nessun dato è stato cancellato.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snapshot.data!.where((r) => r.version == _version).toList();
        final markets = all.map((r) => r.market).toSet().toList()..sort();
        final leagues = <int, String>{
          for (final r in all) r.leagueId: '${r.country} · ${r.league}',
        };
        final selected = all.where((r) =>
            (_market == null || r.market == _market) &&
            (_leagueId == null || r.leagueId == _leagueId)).toList();
        final evidence = GoalVdLineExtraEvidence.fromRecords(selected);
        final validation = _market != null && _leagueId != null
            ? const GoalVdLineExtraTemporalValidation().evaluate(
                selected, market: _market!, leagueId: _leagueId!,
              ) : null;
        final segments = <String, List<GoalVdLineExtraObservation>>{};
        for (final r in selected) {
          (segments[r.market] ??= []).add(r);
        }
        final names = segments.keys.toList()..sort();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Archivio locale delle stime registrate prima della partita. '
              'Le metriche sono descrittive: non certificano la previsione '
              'e non vengono usate per modificare le schedine ufficiali.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _checking ? null : _refresh,
              icon: _checking
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
              label: Text(_checking ? 'Verifica in corso' : 'Aggiorna esiti'),
            ),
            OutlinedButton.icon(
              onPressed: _checking ? null : () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GoalVdLineEventStudyScreen()),
              ),
              icon: const Icon(Icons.timeline),
              label: const Text('Studio cronologia gol'),
            ),
            if (_message != null) Text(_message!),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _version,
              decoration: const InputDecoration(labelText: 'Versione modello'),
              items: const [
                DropdownMenuItem(
                  value: GoalVdLineExtraObservation.modelVersion,
                  child: Text('B82 · Poisson 45/55'),
                ),
                DropdownMenuItem(
                  value: GoalVdLineExtraObservation.empiricalHalfVersion,
                  child: Text('B83 · Modello campionato'),
                ),
                DropdownMenuItem(
                  value: GoalVdLineExtraObservation.teamHalfVersion,
                  child: Text('B83 · Modello squadre'),
                ),
                DropdownMenuItem(
                  value: GoalVdLineExtraObservation.eventVersion,
                  child: Text('B84 · Cronologia gol'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _version = value;
                  _market = null;
                  _leagueId = null;
                });
              },
            ),
            if (all.isEmpty)
              const Text('Nessuna stima registrata per questa versione.'),
            if (all.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('market-$_version'),
                isExpanded: true,
                initialValue: _market,
                decoration: const InputDecoration(labelText: 'Mercato'),
                items: [
                  const DropdownMenuItem<String>(
                      value: null, child: Text('Tutti i mercati')),
                  for (final market in markets)
                    DropdownMenuItem(value: market, child: Text(market)),
                ],
                onChanged: (value) => setState(() => _market = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: ValueKey('league-$_version'),
                isExpanded: true,
                initialValue: _leagueId,
                decoration: const InputDecoration(labelText: 'Campionato'),
                items: [
                  const DropdownMenuItem<int>(
                      value: null, child: Text('Tutti i campionati')),
                  for (final league in leagues.entries)
                    DropdownMenuItem(value: league.key,
                        child: Text(league.value, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (value) => setState(() => _leagueId = value),
              ),
            ],
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Registrate: ${evidence.observations}'),
                    Text('Verificate: ${evidence.resolved} · '
                        'in attesa: ${evidence.observations - evidence.resolved}'),
                    Text('Partite distinte: ${evidence.fixtures} · '
                        'giornate: ${evidence.days}'),
                    if (_market != null) ...[
                      Text('Esiti corretti: ${_percent(evidence.accuracy)}'),
                      Text('Probabilità media: ${_percent(evidence.meanProbability)}'),
                      Text('Brier: ${evidence.brier?.toStringAsFixed(4) ?? 'N/D'}'),
                    ] else
                      const Text('Seleziona un mercato per confrontare probabilità ed esiti. '
                        'Mercati sovrapposti o complementari non formano un unico campione.'),
                    const SizedBox(height: 8),
                    Text(_market != null && evidence.enoughForResearch
                        ? 'Copertura utile per ricerca; validazione prospettica ancora necessaria.'
                        : 'Campione insufficiente per valutare la calibrazione.',
                      style: const TextStyle(color: Colors.orangeAccent)),
                  ],
                ),
              ),
            ),
            if (validation != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Validazione temporale',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(validation.status),
                      Text('Training: ${validation.trainingCount} · '
                          'Test: ${validation.testCount}'),
                      Text('Giornate: ${validation.trainingDays} / '
                          '${validation.testDays}'),
                      if (validation.rawBrier != null) ...[
                        Text('Brier originale: ${validation.rawBrier!.toStringAsFixed(4)}'),
                        Text('Brier calibrato (solo test): ${validation.calibratedBrier!.toStringAsFixed(4)}'),
                        Text('Brier riferimento: ${validation.baselineBrier!.toStringAsFixed(4)}'),
                        const Text('Valori inferiori indicano minore errore. '
                            'Il confronto non attiva la calibrazione.'),
                      ],
                    ],
                  ),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Per la validazione temporale seleziona un singolo '
                    'mercato e un campionato.'),
              ),
            const SizedBox(height: 10),
            for (final name in names)
              Builder(builder: (context) {
                final summary = GoalVdLineExtraEvidence.fromRecords(segments[name]!);
                return ListTile(
                  title: Text(name),
                  subtitle: Text(
                    '${summary.resolved}/${summary.observations} verificate · '
                    '${summary.fixtures} partite · Brier '
                    '${summary.brier?.toStringAsFixed(3) ?? 'N/D'}'),
                  trailing: Text(_percent(summary.accuracy)),
                );
              }),
          ],
        );
      },
    ),
  );
}
