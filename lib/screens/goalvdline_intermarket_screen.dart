import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../models/match_model.dart';
import '../services/goalvdline_intermarket.dart';
import '../services/goalvdline_intermarket_summary.dart';
import '../services/goalvdline_intermarket_constraints.dart';
import '../services/goalvdline_prematch_eligibility.dart';
import '../services/odds_service.dart';
import '../services/personal_coupon_store.dart';
import '../widgets/save_personal_research_button.dart';

class _BookStudy {
  final IntermarketSnapshot snapshot;
  final IntermarketStudy base;
  final IntermarketExpandedStudy expanded;
  final Map<String,IntermarketRange> ranges;
  final bool consistent;
  final IntermarketSummary summary;
  const _BookStudy(this.snapshot,this.base,this.expanded,this.ranges,this.consistent,this.summary);
  int get groups=>snapshot.pairs.length+snapshot.additional.length;
  bool get informative=>groups>=2&&consistent&&summary.focused.isNotEmpty;
  IntermarketSourceSummary get source=>IntermarketSourceSummary(snapshot,summary,consistent);
}

/// Run CPU-heavy constraint calculations off the UI isolate; only store
/// a bounded batch of provider snapshots in memory. No extra HTTP here.
List<_BookStudy> _analyzeBooks(List<IntermarketSnapshot> snapshots){
  return [for(final s in snapshots.take(10))_studyBook(s)];
}
_BookStudy _studyBook(IntermarketSnapshot s){
  final study=const GoalVdLineIntermarket().analyze(s);
  final expanded=const GoalVdLineIntermarketConstraints().analyze(s);
  final ranges=<String,IntermarketRange>{};
  bool consistent=expanded.unavailable==null&&(!s.complete||study.coherent);
  String canonical(String name)=>switch(name){
    'Entrambe segnano'=>'GOAL','2-0 esatto'=>'2-0','0-2 esatto'=>'0-2',_=>name,
  };
  void addRange(String name,IntermarketRange value){
    final key=canonical(name),old=ranges[key];
    final low=math.max(old?.lower??0.0,value.lower),high=math.min(old?.upper??1.0,value.upper);
    if(low>high+1e-8){consistent=false;return;}
    ranges[key]=IntermarketRange(math.min(low,high),high);
  }
  if(study.coherent)study.ranges.forEach(addRange);
  if(expanded.unavailable==null)expanded.ranges.forEach(addRange);
  final summary=const GoalVdLineIntermarketSummary().analyze(s,consistent:consistent,ranges:ranges);
  return _BookStudy(s,study,expanded,Map.unmodifiable(ranges),consistent,summary);
}
class _FixtureStudy{
  final List<_BookStudy> books;
  final String diagnostic;
  final int sources;
  const _FixtureStudy(this.books,this.diagnostic,this.sources);
  bool get informative=>books.any((b)=>b.informative);
  List<_BookStudy> get ordered=>[...books]..sort((a,b){
    final usable=(b.informative?1:0).compareTo(a.informative?1:0);
    if(usable!=0)return usable;
    final count=b.groups.compareTo(a.groups);
    return count!=0?count:b.snapshot.updatedAt.compareTo(a.snapshot.updatedAt);
  });
  String get status=>informative?'Incroci disponibili':
    books.isEmpty?'Quote non utilizzabili':
    books.every((b)=>b.groups<2)?'Solo un gruppo per fonte: incrocio non disponibile':
    books.any((b)=>!b.consistent)?'Vincoli discordanti o dati insufficienti':'Nessun intervallo informativo';
}

class GoalVdLineIntermarketScreen extends StatefulWidget {
  final List<MatchModel> matches;
  final bool italianOnly;
  const GoalVdLineIntermarketScreen({super.key,required this.matches,required this.italianOnly});
  @override
  State<GoalVdLineIntermarketScreen> createState()=>_IntermarketState();
}
class _IntermarketState extends State<GoalVdLineIntermarketScreen>{
  static const batchSize=20;
  final _odds=OddsService();
  final _results=<int,_FixtureStudy>{};
  bool _busy=false,_stop=false,_onlyInformative=false;
  int _progress=0,_total=0;
  String? _message;
  List<MatchModel> get _eligible=>{
    for(final m in widget.matches)if(m.fixtureId>0&&GoalVdLinePrematchEligibility.allows(m))m.fixtureId:m
  }.values.toList();
  bool _providerBlocked(OddsLookupStatus? s)=>const {
    OddsLookupStatus.quotaOrRateLimit,OddsLookupStatus.providerCooldownActive,
    OddsLookupStatus.proxyConfigurationError,OddsLookupStatus.proxyAccessDenied,
    OddsLookupStatus.proxyRouteUnavailable,OddsLookupStatus.upstreamUnavailable,
    OddsLookupStatus.networkError,
  }.contains(s);
  String _diagnostic(OddsLookupDiagnostic? d,FixtureMarketOdds? data){
    if(data?.intermarketDiagnostic!=null)return data!.intermarketDiagnostic!;
    return switch(d?.status){
      OddsLookupStatus.noFeedRows=>'Il feed non ha restituito quote per questa partita.',
      OddsLookupStatus.noItalianBookmakers=>'Nessun bookmaker compatibile con il filtro Italia.',
      OddsLookupStatus.noBookmakers=>'Nessun bookmaker restituito.',
      OddsLookupStatus.unsupportedMarkets=>'Mercati non riconosciuti o incompleti.',
      OddsLookupStatus.quotaOrRateLimit||OddsLookupStatus.providerCooldownActive=>'Limite temporaneo del feed: elaborazione sospesa.',
      _=>'Stato feed: '+(d?.status.name??'nessuna risposta'),
    };
  }
  Future<void> _runBatch()async{
    if(_busy)return;
    final pending=_eligible.where((m)=>!_results.containsKey(m.fixtureId)).take(batchSize).toList();
    if(pending.isEmpty)return;
    setState((){_busy=true;_stop=false;_progress=0;_total=pending.length;_message=null;});
    try{
      for(final match in pending){
        if(!mounted||_stop)break;
        if(!GoalVdLinePrematchEligibility.allows(match))continue;
        final kickoff=DateTime.tryParse(match.date);
        if(kickoff==null){setState(()=>_results[match.fixtureId]=const _FixtureStudy([],'Orario non verificabile.',0));continue;}
        final data=OddsService.peekCachedFixtureOdds(fixtureId:match.fixtureId,italianBookmakerOnly:widget.italianOnly)
          ??await _odds.getFixtureMarketOdds(fixtureId:match.fixtureId,italianBookmakerOnly:widget.italianOnly);
        if(!mounted||_stop)break;
        final diagnostic=_odds.diagnosticFor(fixtureId:match.fixtureId,italianBookmakerOnly:widget.italianOnly);
        if(data==null&&_providerBlocked(diagnostic?.status)){
          setState(()=>_message=_diagnostic(diagnostic,data)+' Riprendi manualmente quando disponibile.');
          break;
        }
        final snapshots=(data?.intermarketSnapshots??const <IntermarketSnapshot>[])
          .where((s)=>s.usable(fixture:match.fixtureId,kickoff:kickoff,now:DateTime.now())).toList();
        final books=await compute(_analyzeBooks,snapshots);
        if(!mounted||_stop)break;
        final reason=_diagnostic(diagnostic,data);
        setState((){
          _results[match.fixtureId]=_FixtureStudy(books,
            snapshots.isEmpty&&data?.intermarketSnapshots.isNotEmpty==true?
              reason+' · Rilevazioni scadute o non più pre-match.':reason,snapshots.length);
          _progress++;
        });
      }
    }catch(_){if(mounted)setState(()=>_message='Elaborazione parziale: feed o calcolo non disponibile. Riprova.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override
  void dispose(){_stop=true;_odds.dispose();super.dispose();}
  String _competition(MatchModel m)=> (m.league.toUpperCase().startsWith('AFC ')?'Asia':m.country)+' · '+m.league;
  String _pct(double p)=>'${(p*100).toStringAsFixed(1)}%';
  String _label(IntermarketMarket m)=>switch(m){
    IntermarketMarket.bothScore=>'Gol / No Gol',
    IntermarketMarket.over15=>'Over / Under 1.5',
    IntermarketMarket.homeScores=>'Casa segna / non segna',
    IntermarketMarket.awayScores=>'Ospite segna / non segna',
  };
  @override
  Widget build(BuildContext context){
    final eligible=_eligible;
    final checked=eligible.where((m)=>_results.containsKey(m.fixtureId)).toList()
      ..sort((a,b)=>(_results[b.fixtureId]!.informative?1:0).compareTo(_results[a.fixtureId]!.informative?1:0));
    final available=checked.where((m)=>_results[m.fixtureId]!.informative).length;
    final remaining=eligible.length-checked.length;
    return Scaffold(appBar:AppBar(title:const Text('Quote Lab · Intermarket')),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        const Text('Laboratorio indipendente · analisi del palinsesto selezionato'),
        Text(widget.italianOnly?'Filtro bookmaker Italia attivo':'Tutti i bookmaker del feed'),
        Text('Partite future: ${eligible.length} · esaminate: ${checked.length} · incroci disponibili: $available'),
        FilledButton.icon(onPressed:_busy||remaining==0?null:_runBatch,
          icon:const Icon(Icons.analytics_outlined),
          label:Text(remaining==0?'Analisi completata':'Analizza palinsesto · ${math.min(batchSize,remaining)} partite')),
        if(_busy)...[
          LinearProgressIndicator(value:_total==0?null:_progress/_total),
          Text('Elaborazione $_progress/$_total'),
          OutlinedButton(onPressed:()=>setState(()=>_stop=true),child:const Text('Interrompi dopo il controllo corrente')),
        ],
        if(_message!=null)Text(_message!,style:const TextStyle(color:Colors.amberAccent)),
        if(!_busy&&checked.any((m)=>!_results[m.fixtureId]!.informative))
          OutlinedButton(onPressed:(){
            setState(()=>_results.removeWhere((_,r)=>!r.informative));
            _runBatch();
          },child:const Text('Riprova dati non disponibili (rispetta la cache)')),
        SwitchListTile(value:_onlyInformative,onChanged:(v)=>setState(()=>_onlyInformative=v),
          title:const Text('Solo partite con incroci disponibili')),
        const Text('Blocchi fino a 20 partite. Nessuna selezione manuale richiesta. Quote dello stesso bookmaker e aggiornamento entro 4 ore.'),
        for(final m in checked)
          if(!_onlyInformative||_results[m.fixtureId]!.informative)
            Card(child:ListTile(
              title:Text(m.homeTeam+' – '+m.awayTeam),
              subtitle:Text(_competition(m)+'\n'+_results[m.fixtureId]!.status+
                ' · '+_results[m.fixtureId]!.sources.toString()+' rilevazioni'+_preview(m,_results[m.fixtureId]!)),
              leading:Icon(_results[m.fixtureId]!.informative?Icons.analytics_outlined:Icons.info_outline),
              trailing:const Icon(Icons.chevron_right),
              onTap:()=>_open(m,_results[m.fixtureId]!),
            )),
      ]));
  }
  String _range(IntermarketRange r)=>(r.upper-r.lower).abs()<1e-8?
    _pct(r.lower):_pct(r.lower)+' – '+_pct(r.upper);
  String _preview(MatchModel match,_FixtureStudy result){
    final books=_currentBooks(match,result);
    if(books.isEmpty||!books.first.informative)return '';
    final ref=books.first,f=ref.summary.focused.first;
    return '\n'+f.market+' · '+_range(f.range)+' · '+ref.snapshot.bookmaker;
  }
  bool _fresh(_BookStudy b,MatchModel m){
    final kickoff=DateTime.tryParse(m.date);
    return kickoff!=null&&b.snapshot.usable(fixture:m.fixtureId,kickoff:kickoff,now:DateTime.now());
  }
  List<_BookStudy> _currentBooks(MatchModel match,_FixtureStudy result){
    final latest=<int,_BookStudy>{};
    for(final b in result.ordered.where((b)=>_fresh(b,match))){
      final old=latest[b.snapshot.bookmakerId];
      if(old==null||b.snapshot.updatedAt.isAfter(old.snapshot.updatedAt))latest[b.snapshot.bookmakerId]=b;
    }
    return result.ordered.where((b)=>identical(latest[b.snapshot.bookmakerId],b)).toList();
  }
  void _open(MatchModel match,_FixtureStudy result){
    Navigator.push(context,MaterialPageRoute<void>(builder:(_){
      final books=_currentBooks(match,result);
      final ref=books.isEmpty?null:books.first;
      final compare=const GoalVdLineIntermarketSummary();
      final sources=compare.latest(books.map((b)=>b.source));
      final cross=compare.compareSources(sources,cross:true);
      final direct=compare.compareSources(sources,cross:false);
      return Scaffold(
        appBar:AppBar(title:Text(match.homeTeam+' – '+match.awayTeam)),
        body:ListView(padding:const EdgeInsets.all(16),children:[
          Text(_competition(match)),
          Text('${sources.length} bookmaker recenti · ${sources.where((s)=>s.consistent).length} senza contraddizioni rilevate'),
          const Text('Studio descrittivo indipendente. Non è una previsione validata.'),
          if(ref==null)const Text('Nessuna rilevazione ancora utilizzabile; ripeti l’analisi pre-match.'),
          if(ref!=null)_overview(ref,match),
          if(cross.isNotEmpty)_comparison('Confronto deduzioni tra bookmaker',cross),
          if(direct.isNotEmpty)_comparison('Confronto quote normalizzate',direct),
          ExpansionTile(title:const Text('Diagnostica del feed'),children:[
            Padding(padding:const EdgeInsets.all(12),child:Text(result.diagnostic)),
            if(result.sources>result.books.length)Text('Esaminate ${result.books.length} rilevazioni su ${result.sources}.'),
            if(books.length<result.books.length)const Text('Rilevazioni superate o non più utilizzabili escluse.'),
          ]),
          for(final b in books)_snapshot(b,match),
        ]));
    }));
  }
  Widget _saveFinding(_BookStudy b,MatchModel match,IntermarketFinding f){
    final kickoff=DateTime.tryParse(match.date);
    if(kickoff==null||!b.consistent||!_fresh(b,match)||!f.focused)return const SizedBox.shrink();
    return SavePersonalResearchButton(observations:[PersonalResearchObservation(
      fixtureId:b.snapshot.fixtureId.toString(),match:match.homeTeam+' – '+match.awayTeam,
      market:f.market,method:'Intermarket',bookmaker:b.snapshot.bookmaker,
      country:match.country,league:match.league,kickoffAt:kickoff,quotedAt:b.snapshot.updatedAt,
      lower:f.range.lower,upper:f.range.upper)]);
  }
  Widget _finding(IntermarketFinding f,{_BookStudy? book,MatchModel? match})=>Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(f.market),
        trailing:Text(_range(f.range),style:const TextStyle(fontWeight:FontWeight.bold)),
        subtitle:Text(f.explanation)),
      if(book!=null&&match!=null)_saveFinding(book,match,f),
    ]);
  Widget _overview(_BookStudy b,MatchModel match){
    final direct=b.summary.direct.entries.where((e)=>!e.key.startsWith('HCP ')).toList()
      ..sort((a,b)=>b.value.compareTo(a.value));
    return Card(child:Padding(
      padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Sintesi matematica',style:Theme.of(context).textTheme.titleLarge),
        Text('${b.snapshot.bookmaker} · ${b.groups} gruppi completi · ${b.snapshot.updatedAt.toLocal().toString().substring(0,16)}'),
        const Text('Fonte di riferimento scelta per disponibilità delle deduzioni, numero di gruppi e data, non per accuratezza.'),
        const Divider(),
        const Text('Deduzioni da mercati differenti',style:TextStyle(fontWeight:FontWeight.bold)),
        if(!b.informative)const Text('Nessuna indicazione sufficientemente definita. Non forziamo un risultato.'),
        for(final f in b.summary.focused.take(3))_finding(f,book:b,match:match),
        if(b.summary.focused.length>3)const Text('Altre deduzioni nei dettagli del bookmaker.'),
        const Divider(),
        const Text('Quote di partenza · probabilità implicite',style:TextStyle(fontWeight:FontWeight.bold)),
        for(final f in direct.take(5))ListTile(dense:true,contentPadding:EdgeInsets.zero,
          title:Text(f.key),trailing:Text(_pct(f.value))),
        const Text('Ordinamento descrittivo per limite inferiore; nessuna selezione automatica. Intervalli ampi e risultati esatti nel dettaglio.'),
        if(!b.consistent)const Text('Contraddizioni: nessuna deduzione salvabile.',style:TextStyle(color:Colors.amberAccent)),
      ])));
  }
  Widget _comparison(String title,List<IntermarketComparison> rows)=>Card(child:ExpansionTile(
    title:Text(title),subtitle:Text('${rows.length} mercati confrontabili'),
    children:[
      const Padding(padding:EdgeInsets.all(10),child:Text('Minimo e massimo osservati tra fonti distinte. Non sono un intervallo di confidenza, né una nuova probabilità aggregata.')),
      for(final r in rows)ListTile(dense:true,title:Text(r.market),
        subtitle:Text('${r.sources.length} bookmaker · ${r.sources.join(', ')}'),
        trailing:Text(_range(IntermarketRange(r.lower,r.upper)))),
    ]));
  Widget _snapshot(_BookStudy b,MatchModel match){
    final s=b.snapshot;
    final scores=RegExp(r'^\d+-\d+$');
    return Card(child:ExpansionTile(
      title:Text(s.bookmaker+' #'+s.bookmakerId.toString()),
      subtitle:Text('${b.groups} gruppi completi · ${b.consistent?'nessuna contraddizione rilevata':'vincoli discordanti'}'),
      children:[
        Padding(padding:const EdgeInsets.all(12),child:Text('Feed: ${s.updatedAt.toLocal().toString().substring(0,16)} · ${s.pairs.length}/4 coppie base')),
        if(b.summary.divergences.isNotEmpty)ExpansionTile(
          initiallyExpanded:true,title:const Text('Divergenze tra mercati'),
          children:[
            for(final d in b.summary.divergences)ListTile(title:Text(d.event),
              subtitle:Text('${d.first}: ${_pct(d.a)}\n${d.second}: ${_pct(d.b)}'),
              trailing:Text('${(d.gap*100).toStringAsFixed(2)} pp')),
            const Padding(padding:EdgeInsets.all(10),child:Text('Differenze tra normalizzazioni; possibili margini diversi e arrotondamenti. Non è un segnale predittivo.')),
          ]),
        if(!b.consistent)Padding(padding:const EdgeInsets.all(12),child:Text(
          b.expanded.unavailable??b.base.unavailable??'Vincoli discordanti: deduzioni sospese.',
          style:const TextStyle(color:Colors.amberAccent))),
        if(!s.complete)const Padding(padding:EdgeInsets.all(12),child:Text('Coppie base parziali: le altre fonti complete restano consultabili.')),
        ExpansionTile(title:const Text('Quote originali e normalizzazione'),children:[
          for(final m in IntermarketMarket.values)ListTile(dense:true,title:Text(_label(m)),
            subtitle:Text(s.pairs[m]==null?'Coppia mancante o ambigua':
              '${s.pairs[m]!.yes.toStringAsFixed(2)} / ${s.pairs[m]!.no.toStringAsFixed(2)} · ${_pct(s.pairs[m]!.normalized)}')),
          for(final g in s.additional.entries)ListTile(dense:true,title:Text(g.key),
            subtitle:Text(g.value.odds.map((q)=>q.toStringAsFixed(2)).join(' / '))),
          for(final f in b.summary.direct.entries)ListTile(dense:true,title:Text(f.key),trailing:Text(_pct(f.value))),
        ]),
        if(b.consistent)...[
          ExpansionTile(title:const Text('Deduzioni incrociate'),children:[
            for(final f in b.summary.cross)_finding(f,book:b,match:match),
            if(b.summary.cross.isEmpty)const Text('Nessuna deduzione da mercati differenti disponibile.'),
          ]),
          ExpansionTile(title:const Text('Equivalenze di un solo mercato'),children:[
            for(final f in b.summary.identities.entries)ListTile(dense:true,title:Text(f.key),trailing:Text(_pct(f.value))),
          ]),
          ExpansionTile(title:const Text('Altri intervalli matematici'),children:[
            const Text('Limiti esterni condizionati, senza verifica globale di fattibilità.'),
            for(final e in b.ranges.entries.where((e)=>!scores.hasMatch(e.key)))ListTile(
              dense:true,title:Text(e.key),trailing:Text(_range(e.value))),
          ]),
          ExpansionTile(title:const Text('Risultati esatti · dettaglio sperimentale'),children:[
            const Text('Intervalli, non probabilità puntuali; non consentono di scegliere un risultato esatto.'),
            for(final e in b.ranges.entries.where((e)=>scores.hasMatch(e.key)))ListTile(
              dense:true,title:Text(e.key),trailing:Text(_range(e.value))),
          ]),
        ],
      ],
    ));
  }
}
