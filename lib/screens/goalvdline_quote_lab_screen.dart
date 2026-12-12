import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/goalvdline_quote_lab.dart';
import '../services/goalvdline_quote_lab_cached_input.dart';
import '../services/goalvdline_quote_lab_local_archive.dart';
import '../services/goalvdline_quote_lab_starter.dart';
import '../services/smartbet_analysis_history_store.dart';

typedef _Input = ({String csv, String bookmaker, String phase, QuoteLabOdds odds, DateTime asOf, List<QuoteLabSample>? localRows, String? excludeId});
typedef _Output = ({int rows, QuoteLabEstimate estimate, QuoteLabValidation validation, QuoteLabFrozenAudit? frozen});

_Output _research(_Input input) {
  const lab = GoalVdLineQuoteLab();
  final rows = input.localRows ?? (input.csv.isEmpty ? <QuoteLabSample>[] : lab.parseCsv(input.csv, bookmaker: input.bookmaker, phase: input.phase));
  return (rows: rows.length,
    estimate: lab.estimate(odds: input.odds, history: rows,
      bookmaker: input.bookmaker, phase: input.phase, asOf: input.asOf, excludeId: input.excludeId),
    validation: lab.validate(rows, bookmaker: input.bookmaker,
      phase: input.phase, asOf: input.asOf),
    frozen: input.asOf.isAfter(DateTime.utc(2026,10,22)) &&
      input.bookmaker == GoalVdLineQuoteLabStarter.bookmaker &&
      input.phase == GoalVdLineQuoteLabStarter.phase && input.localRows == null
      ? lab.auditFrozen(rows, bookmaker: input.bookmaker, phase: input.phase,
        freeze: DateTime.utc(2026,10,22), asOf: input.asOf) : null);
}

class GoalVdLineQuoteLabScreen extends StatefulWidget {
  final GoalVdLineQuoteLabCachedInput? cachedInput;
  const GoalVdLineQuoteLabScreen({super.key,this.cachedInput});
  @override
  State<GoalVdLineQuoteLabScreen> createState() => _GoalVdLineQuoteLabScreenState();
}

class _GoalVdLineQuoteLabScreenState extends State<GoalVdLineQuoteLabScreen> {
  static const _prefix = 'goalvdline_b85_quote_lab_v1_';
  final _csv = TextEditingController(), _book = TextEditingController();
  final _home = TextEditingController(), _draw = TextEditingController(), _away = TextEditingController();
  String _phase = 'prematch';
  bool _busy = true;
  bool _collection=false;
  String _archiveMode='starter';
  String? _savedCsvBook,_savedCsvPhase,_savedCsvText;
  bool get _useLocal=>_archiveMode=='local';
  bool get _useStarter=>_archiveMode=='starter';
  int _localCount=0;
  String? _error;
  _Output? _output;
  QuoteLabOdds? _lastOdds;
  @override
  void initState() {
    super.initState();
    final cached=widget.cachedInput;
    if(cached!=null){
      _home.text=cached.odds.home.toString(); _draw.text=cached.odds.draw.toString();
      _away.text=cached.odds.away.toString(); _book.text=cached.bookmaker;
    }
    _load();
  }
  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _collection=await GoalVdLineQuoteLabLocalArchive.instance.enabled();
      _localCount=(await GoalVdLineQuoteLabLocalArchive.instance.read()).length;
      if (!mounted) return;
      final saved=prefs.getString(_prefix+'archive');
      if(saved!=null){
        final data=jsonDecode(saved) as Map<String,dynamic>;
        final cached=widget.cachedInput;
        _savedCsvBook=data['book'] as String;
        _savedCsvText=data['csv'] as String;
        _savedCsvPhase=data['phase'] as String;
        if(cached==null || (_savedCsvBook==cached.bookmaker && _savedCsvPhase=='prematch')){
          _csv.text=_savedCsvText!;
        }
      }
    } catch (_) {
      if(mounted) _error='Archivio locale non leggibile.';
    } finally {
      if(mounted) {
        setState(()=>_busy=false);
        if(widget.cachedInput!=null && _error==null) await _run();
      }
    }
  }
  void _selectArchive(String mode){
    if(mode=='local'&&!_collection)return;
    setState((){
      _archiveMode=mode;_output=null;_error=null;
      final cached=widget.cachedInput;
      if(mode=='csv' && _savedCsvBook!=null &&
          (cached==null || (_savedCsvBook==cached.bookmaker && _savedCsvPhase=='prematch'))){
        _csv.text=_savedCsvText??'';
        if(cached==null)_book.text=_savedCsvBook!;
        _phase=const ['opening','closing','prematch'].contains(_savedCsvPhase)?_savedCsvPhase!:'prematch';
      }else{
        _phase='prematch';
      }
    });
  }
  Future<void> _setCollection(bool value) async {
    setState(()=>_busy=true);
    try {
      await GoalVdLineQuoteLabLocalArchive.instance.setEnabled(value);
      if(value && widget.cachedInput!=null){
        await GoalVdLineQuoteLabLocalArchive.instance.capture([widget.cachedInput!],at:DateTime.now().toUtc());
      }
      final count=(await GoalVdLineQuoteLabLocalArchive.instance.read()).length;
      if(mounted)setState((){_collection=value;if(!value&&_useLocal)_archiveMode='starter';_localCount=count;_output=null;});
    }catch(_){
      if(mounted)setState(()=>_error='Raccolta non aggiornata; verifica l’archivio.');
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  @override
  void dispose() {
    for(final c in [_csv,_book,_home,_draw,_away]) { c.dispose(); }
    super.dispose();
  }
  double _number(String value) => double.parse(value.trim().replaceAll(',','.'));
  String _pct(double p) => (p*100).toStringAsFixed(1)+'%';
  String _metric(double? x) => x?.toStringAsFixed(4) ?? 'N/D';

  Future<void> _run() async {
    if(_busy) return;
    setState((){_busy=true;_error=null;_output=null;});
    try {
      final enteredBook=_book.text.trim();
      final book=_useStarter?GoalVdLineQuoteLabStarter.bookmaker:enteredBook;
      final csv=_useStarter?await rootBundle.loadString(GoalVdLineQuoteLabStarter.asset):_csv.text.trim();
      final phase=_useStarter?GoalVdLineQuoteLabStarter.phase:_phase;
      if(book.isEmpty) throw const FormatException('Indica la fonte delle quote.');
      if(_archiveMode=='csv' && csv.isEmpty)throw const FormatException('Inserisci uno storico CSV valido.');
      final cached=widget.cachedInput;
      if(cached!=null && (!DateTime.now().isBefore(cached.kickoff) ||
          DateTime.now().difference(cached.updatedAt)>=GoalVdLineQuoteLabCachedInput.researchMaxAge)){
        throw const FormatException('Quote della partita scadute: riapri dal dettaglio.');
      }
      final odds=QuoteLabOdds(_number(_home.text),_number(_draw.text),_number(_away.text));
      if(!odds.valid) throw const FormatException('Inserisci tre quote decimali valide.');
      final cutoff=cached?.updatedAt??DateTime.now().toUtc();
      List<QuoteLabSample>? local;
      if(_useLocal){
        if(!_collection || phase!='prematch')throw const FormatException('Archivio locale: autorizzazione e fase pre-match richieste.');
        final archive=GoalVdLineQuoteLabLocalArchive.instance;
        if(cached!=null)await archive.capture([cached],at:DateTime.now().toUtc());
        final rows=await archive.read();
        final history=SmartBetAnalysisHistoryStore.instance;
        await history.initialize();
        local=archive.samples(rows,history.records,asOf:cutoff)
          .where((r)=>r.bookmaker==book && r.id!=cached?.fixtureId.toString()).toList();
        if(mounted)setState(()=>_localCount=rows.length);
      }
      final result=await compute(_research,(csv:csv,bookmaker:book,phase:phase,
        odds:odds,asOf:cutoff,localRows:local,excludeId:cached?.fixtureId.toString()));
      if(!mounted) return;
      final prefs=await SharedPreferences.getInstance();
      if(_archiveMode=='csv' && csv.isNotEmpty && !await prefs.setString(_prefix+'archive',
          jsonEncode({'csv':csv,'book':book,'phase':phase}))) {
        throw StateError('Archivio non salvato');
      }
      if(mounted) setState((){_output=result;_lastOdds=odds;});
    } on FormatException catch(e) {
      if(mounted) setState(()=>_error=e.message);
    } catch (_) {
      if(mounted) setState(()=>_error='Studio non completato. Verifica archivio e quote.');
    } finally {
      if(mounted) setState(()=>_busy=false);
    }
  }
  Widget _odds(String title,TextEditingController c) => Expanded(child:TextField(
    enabled:!_busy,readOnly:widget.cachedInput!=null,controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true),
    decoration:InputDecoration(labelText:title),onChanged:(_)=>setState(()=>_output=null)));
  @override
  Widget build(BuildContext context) {
    final output=_output;
    final estimate=output?.estimate;
    final validation=output?.validation;
    const names=['1','X','2'];
    return Scaffold(appBar:AppBar(title:const Text('Quote Lab · ricerca')),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        const Text('Laboratorio indipendente. Studia solo quote storiche e risultati, '
          'senza i quattro motori. Nessuna selezione automatica o indicazione di giocata.'),
        SwitchListTile(contentPadding:EdgeInsets.zero,value:_collection,
          title:const Text('Raccolta locale quote autorizzate'),
          subtitle:const Text('Attiva solo se hai il diritto di conservare e studiare i dati del feed. Nessun invio al server.'),
          onChanged:_busy?null:_setCollection),
        Text('Terne archiviate sul dispositivo: $_localCount'),
        const Text('Archivio di ricerca'),
        DropdownButton<String>(isExpanded:true,value:_archiveMode,
          items:[
            const DropdownMenuItem(value:'starter',child:Text('Pinnacle · storico incluso (2.588)')),
            const DropdownMenuItem(value:'csv',child:Text('CSV personale')),
            if(_collection)const DropdownMenuItem(value:'local',child:Text('Archivio locale autorizzato')),
          ],onChanged:_busy?null:(v){if(v!=null)_selectArchive(v);}),
        if(_useStarter)...[
          const Text('TipsAudit · CC BY 4.0 · https://tipsaudit.com'),
          Text('2.588 partite · 69 giorni · ${GoalVdLineQuoteLabStarter.period}'),
          const Text('Campione selezionato, non intero palinsesto. Orario di pubblicazione della rilevazione, non aggiornamento esatto del bookmaker.'),
          const Text('Confronto esplorativo con Pinnacle, anche se le quote inserite provengono da un altro bookmaker. Non è una calibrazione di quel bookmaker.',
            style:TextStyle(color:Colors.orangeAccent)),
        ],
        const SizedBox(height:12),
        if(widget.cachedInput!=null) ...[
          Text(widget.cachedInput!.matchLabel,style:const TextStyle(fontWeight:FontWeight.bold)),
          Text('Bookmaker quote: '+widget.cachedInput!.bookmaker),
          Text('Quote pre-match già in cache · aggiornamento feed UTC: '+widget.cachedInput!.updatedAt.toIso8601String()),
          const Text('Rilevazione pre-partita del feed (massimo 4 ore), non in tempo reale. Raccolta locale: resta il limite di 30 minuti. Non è una quota di apertura o chiusura certificata.'),
        ],
        if(!_useStarter) TextField(controller:_book,enabled:!_busy,readOnly:widget.cachedInput!=null,
          decoration:const InputDecoration(labelText:'Fonte / bookmaker (identico allo storico)'),
          onChanged:(_)=>setState(()=>_output=null)),
        if(_archiveMode=='csv') DropdownButtonFormField<String>(key:ValueKey('phase-$_archiveMode'),initialValue:_phase,
          decoration:const InputDecoration(labelText:'Fase di rilevazione delle quote'),
          items:const [
            DropdownMenuItem(value:'opening',child:Text('Apertura')),
            DropdownMenuItem(value:'prematch',child:Text('Pre-match')),
            DropdownMenuItem(value:'closing',child:Text('Chiusura')),
          ],onChanged:_busy||_useLocal||widget.cachedInput!=null?null:(v){if(v!=null)setState((){_phase=v;_output=null;});}),
        const SizedBox(height:12),
        if(_archiveMode=='csv') const Text('Archivio CSV: id,kickoff,quoted_at,known_at,1,X,2,result. '
          'Date ISO UTC con Z, quote decimali con punto, risultato 1/X/2. '
          'ID univoci per partita; massimo 10000 righe. '
          'Usa soltanto dati reali con provenienza e orari documentati.'),
        if(_archiveMode=='csv') TextField(controller:_csv,enabled:!_busy,maxLines:5,
          decoration:const InputDecoration(labelText:'Incolla archivio storico CSV'),
          onChanged:(_)=>setState(()=>_output=null)),
        const SizedBox(height:12),
        Row(children:[_odds('Quota 1',_home),const SizedBox(width:8),
          _odds('Quota X',_draw),const SizedBox(width:8),_odds('Quota 2',_away)]),
        const SizedBox(height:16),
        FilledButton.icon(onPressed:_busy?null:_run,
          icon:const Icon(Icons.analytics_outlined),label:const Text('Analizza configurazione')),
        if(_busy) const LinearProgressIndicator(),
        if(_error!=null) Text(_error!,style:const TextStyle(color:Colors.orangeAccent)),
        if(output!=null && estimate!=null && validation!=null)...[
          const Divider(),
          Text('Archivio: '+output.rows.toString()+' partite distinte'),
          if(_useStarter) const Text('Frequenze riferite al campione Pinnacle/TipsAudit, non a tutti i bookmaker.'),
          Text('Margine teorico: '+_pct(_lastOdds!.margin)),
          if(_lastOdds!.margin>0.15) const Text('Margine elevato: verifica che le quote appartengano allo stesso mercato e momento.',
            style:TextStyle(color:Colors.orangeAccent)),
          Text('Configurazioni simili: '+estimate.sampleSize.toString()+
            ' · giorni distinti: '+estimate.days.toString()),
          for(var i=0;i<3;i++) ListTile(contentPadding:EdgeInsets.zero,
            title:Text('Esito '+names[i]),
            subtitle:Text('Quote normalizzate: '+_pct(estimate.baseline[i])+
              ' · frequenza: '+(estimate.frequency==null?'N/D':_pct(estimate.frequency![i]))),
            trailing:Text(estimate.candidate==null?'N/D':_pct(estimate.candidate![i]))),
          if(estimate.frequency==null) const Text('Campione insufficiente: almeno 100 partite simili in 30 giorni distinti.')
          else Text('Esito storico più frequente: '+(estimate.mostFrequent==null?'parità':names[estimate.mostFrequent!])+
            ' · frequenza descrittiva, non prova di superiorità.'),
          if(estimate.candidate!=null)
            Text('Esito con stima candidata più alta: '+
              (estimate.mostLikelyCandidate==null?'parità':names[estimate.mostLikelyCandidate!])+
              ' · modello sperimentale, non validato per uso operativo.'),
          const Divider(),
          const Text('Verifica cronologica · ultimi 20% dello storico, esclusi dall’addestramento'),
          Text('Valutati: '+validation.evaluated.toString()+'/'+validation.eligible.toString()+
            ' · giorni: '+validation.days.toString()),
          Text('Brier quote: '+_metric(validation.baselineBrier)+
            ' · Brier candidato: '+_metric(validation.candidateBrier)),
          if(validation.baselineBrier!=null && validation.candidateBrier!=null)
            Text(validation.candidateBrier!<validation.baselineBrier!
              ?'Brier candidato inferiore nel test esplorativo; non prova di superiorità stabile.'
              :'Il candidato non migliora il Brier delle quote nel test.'),
          Text(validation.adequate?'Campione esplorativo: non prova di superiorità.':
            'Validazione insufficiente (100 partite e 30 giorni minimi).'),
          if(output.frozen!=null)...[
            const Divider(),
            const Text('Audit esplorativo congelato al 22/10/2026 UTC'),
            Text('Apprendimento: ${output.frozen!.training} · '
              'Validazione: ${output.frozen!.holdout} · '
              'Idonei: ${output.frozen!.evaluated} · Giorni: ${output.frozen!.days}'),
            Text('Copertura: ${output.frozen!.coverage==null?"N/D":_pct(output.frozen!.coverage!)}'),
            Text('Brier quote: ${_metric(output.frozen!.baselineBrier)} · '
              'Brier candidato: ${_metric(output.frozen!.candidateBrier)}'),
            Text('Log Loss quote: ${_metric(output.frozen!.baselineLogLoss)} · '
              'Log Loss candidato: ${_metric(output.frozen!.candidateLogLoss)}'),
            Text(output.frozen!.eligibleForFurtherStudy
              ?'Soglie esplorative superate; richiede una nuova validazione.'
              :'Nessuna evidenza sufficiente per un miglioramento.'),
          ],
          const Text('La provenienza dei CSV importati non è verificata automaticamente. '
            'Nessuna previsione è integrata nelle schedine.'),
        ],
      ]));
  }
}
