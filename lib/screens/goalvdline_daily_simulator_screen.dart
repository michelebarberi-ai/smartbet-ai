import 'dart:async';

import 'package:flutter/material.dart';

import '../models/match_model.dart';
import '../repositories/match_repository.dart';
import '../services/goalvdline_daily_simulator_run.dart';
import '../services/goalvdline_daily_simulator_memory.dart';
import '../services/goalvdline_daily_simulator_selection.dart';
import '../services/italy_schedule_filter.dart';

const _background = Color(0xFF091827);
const _panel = Color(0xFF142B40);
const _border = Color(0xFF29455C);
const _accent = Color(0xFF27E887);
const _secondary = Color(0xFFB7CBDC);

String _percent(double p) => '${(100*p).toStringAsFixed(1).replaceAll('.', ',')}%';
String _decimal(double n) => n.toStringAsFixed(2).replaceAll('.', ',');
String _two(int n) => n.toString().padLeft(2,'0');
String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String _integer(int n) => n.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Replaces the old Results of the Day route, without adding a menu item.
/// Calendar data only; the worker uses the independent third brain.
class GoalVdLineDailySimulatorScreen extends StatefulWidget {
  final DailySimulatorRunService? service;
  final Future<List<MatchModel>> Function(DateTime date)? loadCalendar;
  final DateTime? initialDate;

  const GoalVdLineDailySimulatorScreen({
    super.key, this.service, this.loadCalendar, this.initialDate,
  });

  @override
  State<GoalVdLineDailySimulatorScreen> createState() =>
    _GoalVdLineDailySimulatorScreenState();
}

class _GoalVdLineDailySimulatorScreenState extends State<GoalVdLineDailySimulatorScreen> {
  late final DailySimulatorRunService _service;
  late DateTime _selectedDate;
  bool _italySchedule = true;
  bool _running = false;
  bool _cancelRequested = false;
  String _progress = '';
  String? _error;
  DailySimulatorRunResult? _result;
  DailySimulatorMemorySummary? _memorySummary;
  bool _memoryUnavailable = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? DailySimulatorRunService.production();
    _selectedDate = DateUtils.dateOnly(widget.initialDate ?? DateTime.now());
    unawaited(_refreshMemory());
  }

  Future<void> _refreshMemory() async {
    final archive = _service.memory;
    if (archive == null) return;
    try {
      final value = await archive.summary();
      if (mounted) setState(() {
        _memorySummary = value;
        _memoryUnavailable = false;
      });
    } catch (_) {
      if (mounted) setState(() => _memoryUnavailable = true);
    }
  }

  @override
  void dispose() {
    _cancelRequested = true;
    super.dispose();
  }

  Future<void> _pickDate() async {
    if (_running) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final last = DateTime(today.year, today.month, today.day + 6);
    final initial = _selectedDate.isBefore(today) || _selectedDate.isAfter(last)
      ? today : _selectedDate;
    final picked = await showDatePicker(context: context, initialDate: initial,
      firstDate: today, lastDate: last);
    if (!mounted || picked == null || _running) return;
    setState(() {
      _selectedDate = DateUtils.dateOnly(picked);
      _result = null;
      _error = null;
    });
  }

  void _cancel() {
    if (!_running || _cancelRequested) return;
    setState(() {
      _cancelRequested = true;
      _progress = 'Interruzione in corso…';
    });
  }

  Future<void> _generate() async {
    if (_running) return;
    setState(() {
      _running = true;
      _cancelRequested = false;
      _error = null;
      _result = null;
      _progress = 'Caricamento del palinsesto…';
    });
    try {
      final load = widget.loadCalendar ?? MatchRepository.getMatchesByDate;
      final calendar = await load(_selectedDate).timeout(const Duration(seconds: 45));
      if (!mounted) return;
      if (_cancelRequested) {
        setState(() => _error = 'Simulazione interrotta.');
        return;
      }
      final fixtures = _italySchedule
        ? calendar.where(ItalyScheduleFilter.allows).toList(growable:false)
        : calendar;
      final result = await _service.run(fixtures, enrich: true,
        cancelled: () => !mounted || _cancelRequested,
        onProgress: (message) {
          if (mounted && !_cancelRequested) setState(() => _progress = message);
        });
      if (mounted) {
        setState(() => _result = result);
        await _refreshMemory();
      }
    } catch (_) {
      if (mounted) setState(() => _error = _cancelRequested
        ? 'Simulazione interrotta.'
        : 'Non è stato possibile completare l’analisi. Riprova tra poco.');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final memorySummary = _memorySummary;
    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: _accent,
          brightness: Brightness.dark),
      ),
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          foregroundColor: Colors.white,
          title: const Text('Simulazione Partite AI',
            style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _Panel(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Terzo cervello · Simulatore autonomo',
                    style: TextStyle(color: _accent, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  const Text('5 partite, 20.000 simulazioni ciascuna',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  const Text('Selezione per quantità di storico verificato. '
                    'Solo dati calcistici, senza quote né altri motori AI.',
                    style: TextStyle(color: _secondary, height: 1.4)),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    key: const Key('dailySimulatorDate'),
                    onPressed: _running ? null : _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('${DateUtils.isSameDay(_selectedDate,DateTime.now())
                      ? "Oggi · " : ""}${_date(_selectedDate)}'),
                  ),
                  SwitchListTile(
                    key: const Key('dailySimulatorSchedule'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Palinsesto Italia'),
                    subtitle: Text(_italySchedule
                      ? 'Campionati del palinsesto italiano' : 'Tutti i campionati disponibili'),
                    value: _italySchedule,
                    activeThumbColor: _accent,
                    onChanged: _running ? null : (value) => setState(() {
                      _italySchedule = value;
                      _result = null;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('dailySimulatorStart'),
                      style: FilledButton.styleFrom(backgroundColor: _accent,
                        foregroundColor: _background,
                        padding: const EdgeInsets.symmetric(vertical: 14,horizontal: 12)),
                      onPressed: _running ? null : _generate,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(result == null ? 'Avvia simulazione' : 'Ripeti simulazione'),
                    )),
                ],
              )),
              if (_running) ...[
                const SizedBox(height: 12),
                _Panel(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LinearProgressIndicator(color: _accent),
                    const SizedBox(height: 12),
                    Text(_progress, key: const Key('dailySimulatorProgress')),
                    const SizedBox(height: 6),
                    const Text('Il calcolo avviene sul dispositivo. '
                      'Attendi il completamento delle partite.',
                      style: TextStyle(color: _secondary)),
                    TextButton(onPressed: _cancelRequested ? null : _cancel,
                      child: const Text('Interrompi')),
                  ],
                )),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                _Panel(child: Text(_error!)),
              ],
              if (result != null) ...[
                const SizedBox(height: 12),
                _RunSummary(result: result),
                for (final report in result.reports) ...[
                  const SizedBox(height: 12),
                  _MatchCard(key: ValueKey(report.candidate.match.fixtureId), report: report),
                ],
              ],
              if (memorySummary != null) ...[
                const SizedBox(height: 12),
                _MemoryCard(summary: memorySummary, stale: _memoryUnavailable),
              ] else if (_memoryUnavailable) ...[
                const SizedBox(height: 12),
                const _Panel(child: Text('Memoria del simulatore non disponibile.')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});
  @override
  Widget build(BuildContext context) => Material(
    // ListTile, SwitchListTile and ExpansionTile paint their ink and tile
    // backgrounds on the nearest Material. An opaque DecoratedBox here
    // would hide that feedback and trigger Flutter's debug assertion.
    color: _panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: _border)),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );
}

String _skipLabel(DailySimulatorSkipReason reason) => switch(reason) {
  DailySimulatorSkipReason.kickoffReached => 'calcio d’inizio raggiunto',
  DailySimulatorSkipReason.invalidEvidence => 'storico non valido',
  DailySimulatorSkipReason.workerFailure => 'errore di elaborazione',
  DailySimulatorSkipReason.clockChanged => 'orario del dispositivo cambiato',
};

class _RunSummary extends StatelessWidget {
  final DailySimulatorRunResult result;
  const _RunSummary({required this.result});

  @override
  Widget build(BuildContext context) {
    final e = result.evidence;
    return _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${result.reports.length}/${DailySimulatorSelection.target} partite simulate',
          key: const Key('dailySimulatorCompleted'),
          style: const TextStyle(fontWeight: FontWeight.bold,fontSize: 21)),
        const SizedBox(height: 6),
        Text('${_integer(result.totalSimulations)} simulazioni completate',
          style: const TextStyle(color: _accent,fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text('${e.eligibleFixtures == 1 ? '1 partita ammessa' : '${e.eligibleFixtures} partite ammesse'} · ${e.candidates.length} selezionate',
          style: const TextStyle(color: _secondary)),
        if (result.reports.any((r) => r.simulation.goalsOnly)) Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('${result.reports.where((r) => !r.simulation.goalsOnly).length} con tiri in porta · '
            '${result.reports.where((r) => r.simulation.goalsOnly).length} solo risultati storici',
            style: const TextStyle(color: _secondary))),
        if (result.cancelled) const Padding(padding: EdgeInsets.only(top: 8),
          child: Text('Elaborazione interrotta. Sono visibili solo i risultati completati.'))
        else if (result.remainingToTarget > 0) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(e.eligibleFixtures == 0
            ? 'Nessuna partita non iniziata compatibile con il modello.'
            : e.candidates.length < DailySimulatorSelection.target
              ? 'Storico verificato insufficiente per raggiungere 5 partite. Nessun dato inventato.'
              : 'Alcune partite non sono state completate.')),
        if (e.candidates.length < DailySimulatorSelection.target && e.eligibleFixtures > 0)
          Text('Storico consultato: ${e.seasonRequests} stagioni · ${e.detailRequests} richieste dettagli',
            style: const TextStyle(color: _secondary,fontSize: 12)),
        if (e.failedRequests > 0 || e.providerPaused) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(e.providerPaused
            ? 'Il fornitore dati è in pausa. Disponibile solo lo storico già raccolto.'
            : '${e.failedRequests} richieste storico non riuscite.')),
        if (result.skipped.isNotEmpty) Padding(padding: const EdgeInsets.only(top:8),
          child: Text(result.skipped.map((s) => '#${s.fixtureId}: ${_skipLabel(s.reason)}').join('\n'))),
        const SizedBox(height: 8),
        const Text('Le percentuali sono frequenze stimate dal modello, non certezze. '
          'Lo storico misura la quantità di dati, non l’affidabilità del risultato.',
          style: TextStyle(color: _secondary,fontSize: 12,height: 1.4)),
      ],
    ));
  }
}

String _memoryLabel(DailySimulatorCaptureStatus status) => switch(status) {
  DailySimulatorCaptureStatus.recorded => 'Prima simulazione archiviata',
  DailySimulatorCaptureStatus.alreadyRecorded => 'Prima simulazione già archiviata (invariata)',
  DailySimulatorCaptureStatus.expired => 'Non archiviata: finestra pre-partita chiusa',
  DailySimulatorCaptureStatus.conflict => 'Non archiviata: dati partita discordanti',
  DailySimulatorCaptureStatus.capacityReached => 'Non archiviata: memoria piena',
  DailySimulatorCaptureStatus.unavailable => 'Non archiviata: memoria non disponibile',
  DailySimulatorCaptureStatus.notEnabled => '',
};

class _MemoryCard extends StatelessWidget {
  final DailySimulatorMemorySummary summary;
  final bool stale;
  const _MemoryCard({required this.summary,required this.stale});
  @override
  Widget build(BuildContext context) => _Panel(child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,children: [
      const _SectionTitle('Memoria del simulatore'),
      Text('${summary.recorded == 1 ? '1 partita archiviata' : '${summary.recorded} partite archiviate'}'
        ' · ${summary.pending} in attesa',
        key: const Key('dailySimulatorArchiveCount')),
      if(summary.scoreOnlyRecorded>0) Text('${summary.recorded-summary.scoreOnlyRecorded} modello completo · '
        '${summary.scoreOnlyRecorded} solo risultati; riepilogo complessivo',
        style: const TextStyle(color: _secondary,fontSize: 12)),
      _Metric(label:'Risultati verificati',value:'${summary.resolved}'),
      if(summary.excluded>0) _Metric(label:'Dati discordanti esclusi',value:'${summary.excluded}'),
      if(summary.resolved>0) ...[
        _Metric(label:'Esito 1X2 più frequente corretto',
          value:'${summary.resultHits}/${summary.resolved}'),
        _Metric(label:'Risultato esatto finale più frequente corretto',
          value:'${summary.exactHits}/${summary.resolved}'),
        _Metric(label:'Errore probabilistico 1X2 (Brier)',
          value:_decimal(summary.brier!)),
      ],
      if(summary.halftimeResolved>0) _Metric(label:'Risultato esatto all’intervallo corretto',
        value:'${summary.halftimeHits}/${summary.halftimeResolved}'),
      const SizedBox(height: 6),
      Text(stale?'Ultima lettura disponibile; archivio non aggiornato.':
        'Confronto della prima simulazione con il risultato reale. '
        'I parametri non vengono modificati automaticamente da un singolo esito.',
        style: const TextStyle(color: _secondary,fontSize: 12)),
    ],
  ));
}

class _MatchCard extends StatelessWidget {
  final DailySimulatorMatchReport report;
  const _MatchCard({super.key,required this.report});

  @override
  Widget build(BuildContext context) {
    final m = report.candidate.match;
    final r = report.simulation;
    final kickoff = report.candidate.kickoff.toLocal();
    final topScore = r.exactScores.entries.first;
    return _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${m.country} · ${m.league}',
          style: const TextStyle(color: _secondary,fontSize: 13)),
        const SizedBox(height: 4),
        Text('${m.homeTeam} – ${m.awayTeam}',
          style: const TextStyle(fontWeight: FontWeight.w800,fontSize: 19)),
        const SizedBox(height: 4),
        Text('${_date(kickoff)} · ${_time(kickoff)} (ora locale)',
          style: const TextStyle(color: _secondary,fontSize: 12)),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _background,borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
            const Text('Risultato finale più frequente',style: TextStyle(color: _secondary)),
            const SizedBox(height: 4),
            Wrap(spacing: 12,runSpacing: 4,crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(topScore.key,style: const TextStyle(fontSize: 34,fontWeight: FontWeight.w800)),
                Text(_percent(topScore.value),style: const TextStyle(color: _accent,fontSize: 20,
                  fontWeight: FontWeight.w700)),
              ]),
            _OutcomeRow(probabilities:r.probabilities),
          ]),
        ),
        const SizedBox(height: 10),
        if (report.memoryStatus != DailySimulatorCaptureStatus.notEnabled) ...[
          Text(_memoryLabel(report.memoryStatus),
            style: const TextStyle(color: _secondary,fontSize: 12)),
          const SizedBox(height: 4),
        ],
        if (r.goalsOnly) const Text('Simulazione semplificata · solo risultati reali',
          style: TextStyle(color: _accent,fontWeight: FontWeight.w600)),
        Text('Storico: ${report.homeMatches} casa · ${report.awayMatches} ospite · '
          '${report.competitionMatches} campionato',
          style: const TextStyle(color: _secondary,fontSize: 12,height: 1.4)),
        ExpansionTile(
          key: ValueKey('details-${m.fixtureId}'),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 6),
          title: const Text('Dettagli della simulazione'),
          textColor: _accent, collapsedTextColor: Colors.white,
          children: [
            _Distribution(title:'Risultati esatti finali',scores:r.exactScores),
            const SizedBox(height: 16),
            _Distribution(title:'Risultati esatti all’intervallo',scores:r.halftimeScores),
            _OutcomeRow(probabilities:r.halftimeProbabilities),
            const SizedBox(height: 16),
            const _SectionTitle('Medie per partita'),
            _Metric(label:'Gol casa / ospite',value:'${_decimal(r.meanHomeGoals)} / ${_decimal(r.meanAwayGoals)}'),
            _Metric(label:'Tiri in porta casa / ospite',
              value:r.goalsOnly ? 'Non disponibili' :
                '${_decimal(r.meanHomeShotsOnTarget)} / ${_decimal(r.meanAwayShotsOnTarget)}'),
            const SizedBox(height: 16),
            const _SectionTitle('Probabilità degli esiti finali'),
            for (final market in const ['1X','X2','12','GOAL','NO GOAL','OVER 1.5',
                'UNDER 1.5','OVER 2.5','UNDER 2.5'])
              _Metric(label:market,value:_percent(r.probabilities[market]!)),
            const SizedBox(height: 16),
            const _SectionTitle('Gol per intervallo di 15 minuti'),
            const Text('Probabilità di almeno un gol nell’intervallo e media gol casa / ospite.',
              style: TextStyle(color: _secondary,fontSize: 12)),
            for (var phase=0;phase<6;phase++) Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                _Metric(label:'${phase*15}–${(phase+1)*15} min',
                  value:_percent(r.phaseGoalProbabilities[phase])),
                const SizedBox(height: 4),
                LinearProgressIndicator(value:r.phaseGoalProbabilities[phase],
                  color:_accent,backgroundColor:_border,
                  semanticsLabel:'Probabilità di almeno un gol nell’intervallo ${phase+1}'),
                const SizedBox(height: 4),
                Text('Media: ${_decimal(r.meanPhaseHomeGoals[phase])} / '
                  '${_decimal(r.meanPhaseAwayGoals[phase])}',
                  style: const TextStyle(color: _secondary,fontSize: 12)),
              ]),
            ),
            const SizedBox(height: 10),
            Text(r.goalsOnly ? 'Intervalli e minuti sono scenari teorici ricavati dai gol finali; non sono tempi storici osservati.' :
              'I tempi dei gol sono stime del modello, non minuti osservati.',
              style: TextStyle(color: _secondary,fontSize: 12)),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Una partita simulata (esempio)'),
              children: [
                const Text('Un solo scenario fra le 20.000 prove, non un pronostico dei minuti.',
                  style: TextStyle(color: _secondary,fontSize: 12)),
                _Metric(label:'Intervallo',value:r.illustrativeHalftime),
                _Metric(label:'Finale',value:r.illustrativeFulltime),
                if (r.illustrativeGoals.isEmpty) const Text('Nessun gol nello scenario.'),
                for (final goal in r.illustrativeGoals)
                  _Metric(label:"${goal.minute.floor()+1}' · ${goal.home ? 'Casa' : 'Ospite'}",
                    value:'${goal.homeScore}–${goal.awayScore}'),
              ],
            ),
            Text('${_integer(r.simulations)} prove · dati al '
              '${_date(report.asOf.toLocal())} ${_time(report.asOf.toLocal())}',
              style: const TextStyle(color: _secondary,fontSize: 12)),
          ],
        ),
      ],
    ));
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle(this.label);
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 6),
    child: Text(label,style: const TextStyle(fontWeight: FontWeight.w700,fontSize: 15)));
}

class _Metric extends StatelessWidget {
  final String label, value;
  const _Metric({required this.label,required this.value});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start,children: [
      Expanded(child: Text(label, style: const TextStyle(color: _secondary))),
      const SizedBox(width: 8),
      Flexible(child: Text(value,textAlign: TextAlign.end,
        style: const TextStyle(fontWeight: FontWeight.w600))),
    ]));
}

class _Distribution extends StatelessWidget {
  final String title;
  final Map<String,double> scores;
  const _Distribution({required this.title,required this.scores});
  @override
  Widget build(BuildContext context) {
    final shown = scores.entries.take(5).toList(growable:false);
    final remainder = (1 - shown.fold<double>(0,(n,e)=>n+e.value)).clamp(0,1).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      _SectionTitle(title),
      for (final entry in shown) _Metric(label:entry.key,value:_percent(entry.value)),
      if (scores.length > shown.length) _Metric(label:'Altri risultati',value:_percent(remainder)),
    ]);
  }
}

class _OutcomeRow extends StatelessWidget {
  final Map<String,double> probabilities;
  const _OutcomeRow({required this.probabilities});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top:8),
    child: Row(children:[
      for (final key in const ['1','X','2']) Expanded(child: Column(children: [
        Text(key,style: const TextStyle(color: _secondary,fontSize: 12)),
        Text(_percent(probabilities[key]!),style: const TextStyle(fontWeight: FontWeight.w700,
          fontSize: 16)),
      ])),
    ]));
}
