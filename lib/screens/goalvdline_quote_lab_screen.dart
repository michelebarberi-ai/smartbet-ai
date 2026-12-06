import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/goalvdline_quote_lab.dart';
import '../services/goalvdline_quote_lab_cached_input.dart';

typedef _Input = ({String csv, String bookmaker, String phase, QuoteLabOdds odds, DateTime asOf});
typedef _Output = ({int rows, QuoteLabEstimate estimate, QuoteLabValidation validation});

_Output _research(_Input input) {
  const lab = GoalVdLineQuoteLab();
  final rows = input.csv.isEmpty ? <QuoteLabSample>[] : lab.parseCsv(input.csv, bookmaker: input.bookmaker, phase: input.phase);
  return (rows: rows.length,
    estimate: lab.estimate(odds: input.odds, history: rows,
      bookmaker: input.bookmaker, phase: input.phase, asOf: input.asOf),
    validation: lab.validate(rows, bookmaker: input.bookmaker,
      phase: input.phase, asOf: input.asOf));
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
      if (!mounted) return;
      final saved=prefs.getString(_prefix+'archive');
      if(saved!=null){
        final data=jsonDecode(saved) as Map<String,dynamic>;
        final cached=widget.cachedInput;
        if(cached==null || (data['book']==cached.bookmaker && data['phase']=='prematch')){
          _csv.text=data['csv'] as String;
          _book.text=data['book'] as String;
          final phase=data['phase'] as String;
          if(const ['opening','closing','prematch'].contains(phase)) _phase=phase;
        }else{
          _error='Archivio salvato di fonte o fase diversa: non utilizzato. Resta conservato.';
        }
      }
    } catch (_) {
      if(mounted) _error='Archivio locale non leggibile.';
    } finally {
      if(mounted) setState(()=>_busy=false);
    }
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
      final book=_book.text.trim(), csv=_csv.text.trim(), phase=_phase;
      if(book.isEmpty) throw const FormatException('Indica la fonte delle quote.');
      final cached=widget.cachedInput;
      if(cached!=null && (!DateTime.now().isBefore(cached.kickoff) ||
          DateTime.now().difference(cached.updatedAt)>=const Duration(minutes:30))){
        throw const FormatException('Quote della partita scadute: riapri dal dettaglio.');
      }
      final odds=QuoteLabOdds(_number(_home.text),_number(_draw.text),_number(_away.text));
      if(!odds.valid) throw const FormatException('Inserisci tre quote decimali valide.');
      final result=await compute(_research,(csv:csv,bookmaker:book,phase:phase,
        odds:odds,asOf:cached?.updatedAt??DateTime.now().toUtc()));
      if(!mounted) return;
      final prefs=await SharedPreferences.getInstance();
      if(csv.isNotEmpty && !await prefs.setString(_prefix+'archive',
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
        const SizedBox(height:12),
        if(widget.cachedInput!=null) ...[
          Text(widget.cachedInput!.matchLabel,style:const TextStyle(fontWeight:FontWeight.bold)),
          Text('Quote pre-match già in cache · aggiornamento feed UTC: '+widget.cachedInput!.updatedAt.toIso8601String()),
          const Text('Terna dello stesso bookmaker; non sono quote di apertura o chiusura certificate.'),
        ],
        TextField(controller:_book,enabled:!_busy,readOnly:widget.cachedInput!=null,
          decoration:const InputDecoration(labelText:'Fonte / bookmaker (identico allo storico)'),
          onChanged:(_)=>setState(()=>_output=null)),
        DropdownButtonFormField<String>(initialValue:_phase,
          decoration:const InputDecoration(labelText:'Fase di rilevazione delle quote'),
          items:const [
            DropdownMenuItem(value:'opening',child:Text('Apertura')),
            DropdownMenuItem(value:'prematch',child:Text('Pre-match')),
            DropdownMenuItem(value:'closing',child:Text('Chiusura')),
          ],onChanged:_busy||widget.cachedInput!=null?null:(v){if(v!=null)setState((){_phase=v;_output=null;});}),
        const SizedBox(height:12),
        const Text('Archivio CSV: id,kickoff,quoted_at,known_at,1,X,2,result. '
          'Date ISO UTC con Z, quote decimali con punto, risultato 1/X/2. '
          'ID univoci per partita; massimo 10000 righe. '
          'Usa soltanto dati reali con provenienza e orari documentati.'),
        TextField(controller:_csv,enabled:!_busy,maxLines:5,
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
          Text(validation.adequate?'Campione esplorativo: non prova di superiorità.':
            'Validazione insufficiente (100 partite e 30 giorni minimi).'),
          const Text('La provenienza dei CSV importati non è verificata automaticamente. '
            'Nessuna previsione è integrata nelle schedine.'),
        ],
      ]));
  }
}
