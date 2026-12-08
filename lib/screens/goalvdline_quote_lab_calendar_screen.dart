import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/match_model.dart';
import '../repositories/match_repository.dart';
import '../services/goalvdline_prematch_eligibility.dart';
import '../services/goalvdline_quote_lab.dart';
import '../services/goalvdline_quote_lab_cached_input.dart';
import '../services/goalvdline_quote_lab_starter.dart';
import '../services/italy_schedule_filter.dart';
import '../services/odds_service.dart';
import 'goalvdline_quote_lab_screen.dart';
import 'goalvdline_intermarket_screen.dart';
import 'goalvdline_quote_lab_monitor_screen.dart';
import '../services/goalvdline_quote_lab_monitor.dart';
import 'dart:math' as math;
import '../services/personal_coupon_store.dart';
import '../widgets/save_personal_research_button.dart';

typedef _Batch = ({String csv, List<GoalVdLineQuoteLabCachedInput> inputs});
Map<int, QuoteLabEstimate> _studyBatch(_Batch batch) {
  const lab = GoalVdLineQuoteLab();
  final history = lab.parseCsv(batch.csv,
    bookmaker: GoalVdLineQuoteLabStarter.bookmaker,
    phase: GoalVdLineQuoteLabStarter.phase);
  return {
    for (final input in batch.inputs)
      input.fixtureId: lab.estimate(odds: input.odds, history: history,
        bookmaker: GoalVdLineQuoteLabStarter.bookmaker,
        phase: GoalVdLineQuoteLabStarter.phase,
        asOf: input.updatedAt, excludeId: input.fixtureId.toString()),
  };
}

/// Independent calendar research. Uses the existing fixture and odds caches.
/// No additional sports analysis, learning feed collection or server jobs.
class GoalVdLineQuoteLabCalendarScreen extends StatefulWidget {
  final MatchModel? initialMatch;
  final bool italianOnly;
  const GoalVdLineQuoteLabCalendarScreen({super.key, this.initialMatch,
    this.italianOnly = true});
  @override
  State<GoalVdLineQuoteLabCalendarScreen> createState() =>
      _GoalVdLineQuoteLabCalendarScreenState();
}

class _GoalVdLineQuoteLabCalendarScreenState
    extends State<GoalVdLineQuoteLabCalendarScreen> {
  static const batchSize = 20;
  final _odds = OddsService();
  DateTime _date = DateTime.now();
  late bool _italian;
  bool _busy = false;
  bool _sufficientOnly = false;
  bool _sortDeviation = false;
  String? _monitorMessage;
  String? _error;
  String? _league;
  List<MatchModel> _matches = [];
  final _done = <int>{};
  final _inputs = <int, GoalVdLineQuoteLabCachedInput>{};
  final _estimates = <int, QuoteLabEstimate>{};
  final _failures = <int, String>{};
  int _progress = 0;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _italian = widget.italianOnly;
    if (widget.initialMatch != null) {
      _matches = [widget.initialMatch!];
      _runBatch();
    } else {
      _load();
    }
  }

  // Presentation only; do not alter engine competition filters or weights.
  String _competition(MatchModel m) => '${m.league.toUpperCase().startsWith('AFC ') ? 'Asia' : m.country} · ${m.league}';
  List<MatchModel> get _eligible => _matches.where((m) =>
    GoalVdLinePrematchEligibility.allows(m) &&
    (!_italian || widget.initialMatch != null || ItalyScheduleFilter.allows(m)) &&
    (_league == null || _competition(m) == _league)).toList();

  void _reset() {
    _done.clear(); _inputs.clear(); _estimates.clear(); _failures.clear();
    _progress = 0; _total = 0; _error = null; _monitorMessage = null;
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() { _busy = true; _matches = []; _league = null; _reset(); });
    try {
      final rows = await MatchRepository.getMatchesByDate(_date);
      if (!mounted) return;
      final unique = <int, MatchModel>{};
      for (final match in rows) {
        if (match.fixtureId > 0 && GoalVdLinePrematchEligibility.allows(match)) {
          unique.putIfAbsent(match.fixtureId, () => match);
        }
      }
      final sorted = unique.values.toList()
        ..sort((a,b) => DateTime.parse(a.date).compareTo(DateTime.parse(b.date)));
      setState(() => _matches = sorted);
    } catch (_) {
      if (mounted) setState(() => _error = 'Calendario non disponibile.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = await showDatePicker(context: context, initialDate: _date,
      firstDate: today, lastDate: today.add(const Duration(days: 60)));
    if (!mounted || selected == null) return;
    _date = selected;
    await _load();
  }

  Future<void> _runBatch() async {
    if (_busy) return;
    final pending = _eligible.where((m) => !_done.contains(m.fixtureId))
      .take(batchSize).toList();
    if (pending.isEmpty) return;
    setState(() { _busy = true; _error = null; _progress = 0; _total = pending.length; });
    final acquired = <GoalVdLineQuoteLabCachedInput>[];
    final completed = <int>{};
    final failures = <int,String>{};
    try {
      final csv = await rootBundle.loadString(GoalVdLineQuoteLabStarter.asset);
      if (!mounted) return;
      for (final match in pending) {
        if (!mounted) return;
        if (!GoalVdLinePrematchEligibility.allows(match)) continue;
        var input = GoalVdLineQuoteLabCachedInput.fromResearchMarket(
          match: match, now: DateTime.now(),
          market: OddsService.peekCachedFixtureOdds(fixtureId: match.fixtureId,
            italianBookmakerOnly: _italian)?.matchWinner);
        if (input == null) {
          final market = await _odds.getFixtureMarketOdds(fixtureId: match.fixtureId,
            italianBookmakerOnly: _italian);
          if (!mounted) return;
          final diagnostic = _odds.diagnosticFor(fixtureId: match.fixtureId,
            italianBookmakerOnly: _italian);
          if (diagnostic?.status == OddsLookupStatus.quotaOrRateLimit ||
              diagnostic?.status == OddsLookupStatus.providerCooldownActive) {
            setState(() => _error = 'Limite del feed raggiunto. Analisi parziale; nessun tentativo automatico.');
            break;
          }
          input = GoalVdLineQuoteLabCachedInput.fromResearchMarket(match: match,
            market: market?.matchWinner, now: DateTime.now());
          if (input == null) failures[match.fixtureId] =
            GoalVdLineQuoteLabCachedInput.researchFailure(match: match,
              market: market?.matchWinner, now: DateTime.now(), diagnostic: diagnostic);
        }
        if (input != null) acquired.add(input);
        completed.add(match.fixtureId);
        setState(() => _progress++);
      }
      final estimates = await compute(_studyBatch, (csv: csv, inputs: acquired));
      String? monitorMessage;
      try {
        final monitor=GoalVdLineQuoteLabMonitor.instance;
        if(await monitor.enabled()){
          final added=await monitor.capture(acquired,estimates,at:DateTime.now());
          monitorMessage='Registro prospettico: $added nuove osservazioni.';
        }
      }catch(_){monitorMessage='Registro non aggiornato; analisi visualizzata comunque.';}
      if (!mounted) return;
      setState(() {
        _monitorMessage=monitorMessage;
        _done.addAll(completed);
        _failures.addAll(failures);
        for (final input in acquired) { _failures.remove(input.fixtureId); }
        for (final input in acquired) {
          _inputs[input.fixtureId] = input;
        }
        _estimates.addAll(estimates);
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Studio non completato. Riprova con il feed disponibile.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _pct(double p) => '${(100*p).toStringAsFixed(1)}%';
  String _triple(List<double> values) =>
      '1 ${_pct(values[0])} · X ${_pct(values[1])} · 2 ${_pct(values[2])}';

  double _deviation(int id){
    final e=_estimates[id];final f=e?.frequency;
    if(e==null||f==null)return -1;
    return List.generate(3,(i)=>(f[i]-e.baseline[i]).abs()).reduce(math.max);
  }
  String _wilson(double p,int n){
    if(n<=0)return 'N/D';
    const z=1.96;final d=1+z*z/n;
    final center=(p+z*z/(2*n))/d;
    final half=z*math.sqrt(p*(1-p)/n+z*z/(4*n*n))/d;
    return '${_pct(math.max(0.0,center-half))}–${_pct(math.min(1.0,center+half))}';
  }
  Widget _comparison(QuoteLabEstimate e){
    final f=e.frequency!;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Mercato (grigio) / frequenze storiche (verde)'),
      for(var i=0;i<3;i++) ...[
        Text('${['1','X','2'][i]} · ${_pct(e.baseline[i])} / ${_pct(f[i])} · ${((f[i]-e.baseline[i])*100).toStringAsFixed(1)} pp'),
        LinearProgressIndicator(value:e.baseline[i],color:Colors.grey,backgroundColor:Colors.white12),
        const SizedBox(height:3),
        LinearProgressIndicator(value:f[i],color:Colors.greenAccent,backgroundColor:Colors.white12),
        Text('Intervallo Wilson 95%: ${_wilson(f[i],e.sampleSize)}',style:const TextStyle(fontSize:11)),
      ],
      const Text('Intervalli descrittivi: assumono osservazioni indipendenti, non sono previsioni validate.',style:TextStyle(fontSize:11)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final eligible = _eligible;
    final leagues = _matches.where((m) => !_italian || ItalyScheduleFilter.allows(m))
      .map(_competition).toSet().toList()..sort();
    final checked = eligible.where((m) => _done.contains(m.fixtureId)).toList();
    if(_sortDeviation)checked.sort((a,b)=>_deviation(b.fixtureId).compareTo(_deviation(a.fixtureId)));
    final count = checked.where((m) => _estimates.containsKey(m.fixtureId)).length;
    final remaining = eligible.length - checked.length;
    return Scaffold(appBar: AppBar(title: const Text('Quote Lab')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Ricerca indipendente 1X2 · quote recuperate automaticamente.'),
        const Text('Archivio iniziale TipsAudit/Pinnacle: 2.588 partite. Confronto esplorativo tra fonti; nessun effetto sui motori AI.'),
        OutlinedButton.icon(onPressed:_busy||eligible.isEmpty?null:()=>Navigator.push(context,
          MaterialPageRoute<void>(builder:(_)=>GoalVdLineIntermarketScreen(matches:eligible,italianOnly:_italian))),
          icon:const Icon(Icons.account_tree_outlined),label:const Text('Intermarket · Relazioni tra quote')),
        OutlinedButton.icon(onPressed:_busy?null:()=>Navigator.push(context,
          MaterialPageRoute<void>(builder:(_)=>const GoalVdLineQuoteLabMonitorScreen())),
          icon:const Icon(Icons.insights),label:const Text('Monitoraggio Quote Lab')),
        if (widget.initialMatch == null) ...[
          OutlinedButton.icon(onPressed: _busy ? null : _chooseDate,
            icon: const Icon(Icons.calendar_today),
            label: Text('${_date.day}/${_date.month}/${_date.year}')),
          SwitchListTile(value: _italian, title: const Text('Palinsesto Italia'),
            subtitle: const Text('Compatibilità indicativa, non conferma del sito .it.'),
            onChanged: _busy ? null : (v) => setState(() {
              _italian = v; _league = null; _reset();
            })),
          DropdownButton<String>(isExpanded: true, value: _league ?? '',
            items: [const DropdownMenuItem(value: '', child: Text('Tutti i campionati')),
              for (final league in leagues)
                DropdownMenuItem(value: league, child: Text(league,
                  overflow: TextOverflow.ellipsis))],
            onChanged: _busy ? null : (v) => setState(() {
              _league = v == null || v.isEmpty ? null : v;
            })),
        ],
        Text('Partite future: ${eligible.length} · esaminate: ${checked.length} · quote complete: $count'),
        FilledButton.icon(onPressed: _busy || remaining == 0 ? null : _runBatch,
          icon: const Icon(Icons.analytics_outlined),
          label: Text(remaining == 0 ? 'Analisi completata' : 'Analizza ${remaining < batchSize ? remaining : batchSize} partite')),
        if (!_busy && checked.any((m) => _failures.containsKey(m.fixtureId)))
          OutlinedButton(onPressed: () {
            setState(() { _done.removeAll(_failures.keys); _failures.clear(); });
            _runBatch();
          }, child: const Text('Riprova quote mancanti (rispetta la cache del feed)')),
        const Text('Blocchi fino a 20 partite. Il feed pre-partita aggiorna indicativamente ogni 3 ore; per la ricerca accettiamo rilevazioni entro 4 ore. Non sono quote in tempo reale.'),
        if (_busy) ...[
          LinearProgressIndicator(value: _total > 0 ? _progress / _total : null),
          Text('Elaborazione in corso · $_progress/$_total'),
        ],
        if (_error != null) Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
        if(_monitorMessage!=null)Text(_monitorMessage!),
        SwitchListTile(value:_sortDeviation,title:const Text('Ordina per scostamento storico'),
          subtitle:const Text('Differenza assoluta, non graduatoria di affidabilità.'),
          onChanged:(v)=>setState(()=>_sortDeviation=v)),
        SwitchListTile(value: _sufficientOnly,
          title: const Text('Solo campione sufficiente'),
          onChanged: (v) => setState(() => _sufficientOnly = v)),
        for (final match in checked)
          if (!_sufficientOnly || _estimates[match.fixtureId]?.frequency != null)
            Card(child: ListTile(
              title: Text('${match.homeTeam} - ${match.awayTeam}'),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_competition(match)),
                if (_inputs[match.fixtureId] case final input?) ...[
                  Text(input.bookmaker),
                  Text('Aggiornamento feed: ${input.updatedAt.toLocal().toString().substring(0,16)}'),
                  Text('Quote: ${input.odds.values.map((q) => q.toStringAsFixed(2)).join(' / ')}'),
                  if (_estimates[match.fixtureId] case final estimate?) ...[
                    Text('Implicite: ${_triple(estimate.baseline)}'),
                    Text('Campione: ${estimate.sampleSize} partite · ${estimate.days} giorni'),
                    Text(estimate.frequency == null ? 'Campione insufficiente' :
                      'Frequenze storiche: ${_triple(estimate.frequency!)}'),
                    if(estimate.frequency!=null) ...[
                      Text('Campione sopra soglia: ${estimate.sampleSize} / ${estimate.days} giorni. Studio esplorativo.'),
                      _comparison(estimate),
                      SavePersonalResearchButton(observations:[
                        for(var n=0;n<3;n++)PersonalResearchObservation(
                          fixtureId:match.fixtureId.toString(),match:match.homeTeam+' – '+match.awayTeam,
                          market:['1','X','2'][n],method:'Historical',bookmaker:input.bookmaker,
                          country:match.country,league:match.league,kickoffAt:input.kickoff,
                          quotedAt:input.updatedAt,lower:estimate.frequency![n],upper:estimate.frequency![n],
                          samples:estimate.sampleSize,days:estimate.days),
                      ]),
                    ],
                  ],
                ] else Text(_failures[match.fixtureId] ?? 'Terna 1X2 non disponibile'),
              ]),
              trailing: _inputs.containsKey(match.fixtureId) ? const Icon(Icons.chevron_right) : null,
              onTap: _inputs[match.fixtureId] == null ? null : () =>
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
                  GoalVdLineQuoteLabScreen(cachedInput: _inputs[match.fixtureId]!))),
            )),
        if (widget.initialMatch == null)
          TextButton(onPressed: _busy ? null : () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const GoalVdLineQuoteLabScreen())),
            child: const Text('Studio manuale / importazione CSV (facoltativo)')),
      ]));
  }
}
