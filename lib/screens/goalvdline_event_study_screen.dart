import 'package:flutter/material.dart';

import '../services/goalvdline_event_study_store.dart';
import '../services/goalvdline_extra_goal_catalog.dart';
import '../services/goalvdline_extra_observation_store.dart';
import '../services/goalvdline_verified_goal_timeline.dart';

class GoalVdLineEventStudyScreen extends StatefulWidget {
  final Map<int, String> availableLeagues;
  const GoalVdLineEventStudyScreen({super.key, this.availableLeagues = const {}});

  @override
  State<GoalVdLineEventStudyScreen> createState() =>
      _GoalVdLineEventStudyScreenState();
}

class _GoalVdLineEventStudyScreenState
    extends State<GoalVdLineEventStudyScreen> {
  late Future<List<GoalVdLineEventSample>> _samples;
  bool _collecting = false;
  String? _message;
  int? _league;
  int? _historyLeague;
  int _season = DateTime.now().year;
  String _market = 'PRIMO GOL FT CASA';

  @override
  void initState() {
    super.initState();
    _samples = GoalVdLineEventStudyStore.instance.read();
    if (widget.availableLeagues.isNotEmpty) _historyLeague = widget.availableLeagues.keys.first;
  }

  Future<void> _collect() async {
    if (_collecting) return;
    setState(() { _collecting = true; _message = null; });
    try {
      final records = await GoalVdLineExtraObservationStore.instance.read();
      final result = await GoalVdLineEventStudyStore.instance.collect(records);
      if (!mounted) return;
      setState(() {
        _samples = GoalVdLineEventStudyStore.instance.read();
        _message = result.failed
            ? 'Recupero eventi non riuscito. I dati precedenti sono conservati.'
            : 'Partite esaminate: ${result.attempted} · '
              'Nuove cronologie: ${result.added} · '
              'Non verificabili: ${result.unavailable}.';
        if (result.candidates == 0) {
          _message = 'Nessuna nuova partita con punteggio già verificato. '
              'Prima aggiorna gli esiti nello storico sperimentale.';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _message =
          'Archivio non aggiornato. Nessuna cancellazione eseguita.');
    } finally {
      if (mounted) setState(() => _collecting = false);
    }
  }

  Future<void> _collectHistory() async {
    final league = _historyLeague;
    if (_collecting || league == null) return;
    setState(() { _collecting = true; _message = null; });
    try {
      final result = await GoalVdLineEventStudyStore.instance.collectLeagueHistory(
        leagueId: league, season: _season);
      if (!mounted) return;
      setState(() {
        _samples = GoalVdLineEventStudyStore.instance.read();
        _message = result.failed ? 'Storico non disponibile o provider in pausa. Nessun dato perso.'
            : 'Esaminate ${result.attempted} · aggiunte ${result.added} · '
              'non verificabili ${result.unavailable}.';
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'Raccolta non completata. Archivio precedente conservato.');
    } finally {
      if (mounted) setState(() => _collecting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Studio cronologia gol')),
    body: FutureBuilder<List<GoalVdLineEventSample>>(
      future: _samples,
      builder: (context, snapshot) {
        final samples = snapshot.data ?? const <GoalVdLineEventSample>[];
        final leagues = <int, String>{
          for (final s in samples) s.leagueId: '${s.country} · ${s.league}',
        };
        final historyLeagues = {...widget.availableLeagues, ...leagues};
        final report = _league == null ? null : GoalVdLineEventStudyStore.evaluate(
          samples, leagueId: _league!, market: _market, asOf: DateTime.now(),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Campione locale delle partite analizzate, con '
                'punteggi e cronologie dei gol coerenti. La copertura '
                'del provider può essere parziale; il campione non è casuale. '
                'Le frequenze sono descrittive, non previsioni delle prossime partite.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _collecting || snapshot.hasError ? null : _collect,
              icon: _collecting
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_outlined),
              label: Text(_collecting ? 'Verifica in corso'
                  : 'Raccogli cronologie verificate (max 20)'),
            ),
            if (historyLeagues.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Raccolta mirata per campionato (due richieste al massimo per batch).'),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _historyLeague,
                decoration: const InputDecoration(labelText: 'Campionato da studiare'),
                items: [for (final e in historyLeagues.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                onChanged: _collecting ? null : (v) => setState(() => _historyLeague = v),
              ),
              DropdownButtonFormField<int>(
                initialValue: _season,
                decoration: const InputDecoration(labelText: 'Anno di inizio stagione'),
                items: [for (final y in [DateTime.now().year, DateTime.now().year - 1, DateTime.now().year - 2])
                  DropdownMenuItem(value: y, child: Text('$y'))],
                onChanged: _collecting ? null : (v) { if (v != null) setState(() => _season = v); },
              ),
              OutlinedButton.icon(
                onPressed: _collecting || snapshot.hasError || _historyLeague == null ? null : _collectHistory,
                icon: const Icon(Icons.history),
                label: const Text('Raccogli storico campionato (max 20)'),
              ),
            ],
            if (_message != null) Text(_message!),
            if (snapshot.hasError)
              const Text('Archivio non leggibile. Nessun dato cancellato.')
            else if (!snapshot.hasData)
              const LinearProgressIndicator()
            else ...[
              Text('Partite verificate in archivio: ${samples.length}'),
              if (samples.length >= GoalVdLineEventStudyStore.maxSamples)
                const Text('Limite archivio raggiunto. Nessuna eliminazione automatica.'),
              if (leagues.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _league,
                  decoration: const InputDecoration(labelText: 'Campionato'),
                  hint: const Text('Seleziona un campionato'),
                  items: [
                    for (final e in leagues.entries)
                      DropdownMenuItem(value: e.key,
                          child: Text(e.value, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _league = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _market,
                  decoration: const InputDecoration(labelText: 'Evento'),
                  items: [
                    for (final m in GoalVdLineExtraGoalCatalog.specialGoals
                        .where(GoalVdLineVerifiedGoalTimeline.requiresTimeline))
                      DropdownMenuItem(value: m,
                          child: Text(m, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _market = v);
                  },
                ),
              ],
              if (report != null) ...[
                const SizedBox(height: 12),
                Text('Campione: ${report.fixtures} partite · ${report.days} giornate'),
                if (report.frequency == null)
                  const Text('N/D — servono almeno 100 partite distinte '
                      'e 14 giornate nello stesso campionato.')
                else
                  Text('Frequenza storica: ${(report.frequency! * 100).toStringAsFixed(1)}% '
                      '(${report.hits}/${report.fixtures})'),
              ],
              const SizedBox(height: 12),
              const Text('Nessuna calibrazione o promozione automatica. '
                  'I pronostici ufficiali e Crea Schedina non vengono modificati.'),
            ],
          ],
        );
      },
    ),
  );
}
