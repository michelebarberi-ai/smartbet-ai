import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../models/match_model.dart';
import '../services/goalvdline_intermarket.dart';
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
  const _BookStudy(this.snapshot,this.base,this.expanded,this.ranges,this.consistent);
  int get groups=>snapshot.pairs.length+snapshot.additional.length;
  bool get informative=>groups>=2&&consistent&&ranges.isNotEmpty;
}

/// Run CPU-heavy constraint calculations off the UI isolate; only store
/// a bounded batch of provider snapshots in memory. No extra HTTP here.
List<_BookStudy> _analyzeBooks(List<IntermarketSnapshot> snapshots){
  return [for(final s in snapshots.take(10))_studyBook(s)];
}
_BookStudy _studyBook(IntermarketSnapshot s){
  final study=const GoalVdLineIntermarket().analyze(s);
  const constraints=GoalVdLineIntermarketConstraints();
  var expanded=constraints.analyze(s);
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
  // Never intersect exact base constraints with relaxed margin bounds.
  if(!consistent){
    final relaxed=constraints.analyze(s,marginEnvelope:true);
    expanded=relaxed;
    ranges.clear();
    consistent=relaxed.unavailable==null;
    if(consistent)relaxed.ranges.forEach(addRange);
  }
  return _BookStudy(s,study,expanded,Map.unmodifiable(ranges),consistent);
}
class _FixtureStudy{
  final List<_BookStudy> books;
  final String diagnostic;
  final int sources;
  const _FixtureStudy(this.books,this.diagnostic,this.sources);
  bool get informative=>books.any((b)=>b.informative);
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
  String _pct(double p)=>'${(p*100).toStringAsFixed(1)}%';
  String _competition(MatchModel m)=>'${m.league.toUpperCase().startsWith('AFC ')?'Asia':m.country} · ${m.league}';
  // One latest eligible snapshot per bookmaker. Each complete market is
  // normalized separately. The spread describes source disagreement only.
  List<_BookStudy> _latestBooks(_FixtureStudy result){
    final latest=<int,_BookStudy>{};
    for(final book in result.books){
      final s=book.snapshot,old=latest[s.bookmakerId];
      if(old==null||s.updatedAt.isAfter(old.snapshot.updatedAt))latest[s.bookmakerId]=book;
    }
    return latest.values.toList();
  }
  static const _summaryTargets=['1X','X2','12','Segna solo casa','Segna solo ospite',
    'Casa 2+ gol, ospite 0','Ospite 2+ gol, casa 0','GOAL + OVER 2.5','NO GOAL + UNDER 2.5','MULTIGOL 2-4'];
  List<PersonalResearchObservation> _summaryObservations(_FixtureStudy result,MatchModel match){
    final kickoff=DateTime.tryParse(match.date);
    if(kickoff==null)return [];
    final now=DateTime.now();
    final books=_latestBooks(result).where((b)=>b.informative&&b.snapshot.usable(
      fixture:match.fixtureId,kickoff:kickoff,now:now)).toList();
    return [for(final name in _summaryTargets)for(final b in books)
      if(b.ranges[name] case final range?)PersonalResearchObservation(
        fixtureId:b.snapshot.fixtureId.toString(),match:match.homeTeam+' – '+match.awayTeam,
        market:name,method:b.expanded.marginEnvelope?'IntermarketMargin':'Intermarket',
        bookmaker:b.snapshot.bookmaker,country:match.country,league:match.league,
        kickoffAt:kickoff,quotedAt:b.snapshot.updatedAt,lower:range.lower,upper:range.upper)
    ].take(50).toList();
  }
  Widget _summary(_FixtureStudy result,MatchModel match){
    final latest=_latestBooks(result);
    final observations=_summaryObservations(result,match);
    final values=<String,List<double>>{};
    void add(String name,double p)=>(values[name]??=[]).add(p);
    const names={IntermarketMarket.bothScore:'GOAL',IntermarketMarket.over15:'OVER 1.5',
      IntermarketMarket.homeScores:'CASA SEGNA',IntermarketMarket.awayScores:'OSPITE SEGNA'};
    for(final book in latest){
      final s=book.snapshot;
      final seen=<String>{};
      for(final e in s.pairs.entries){if(e.value.valid){final name=names[e.key]!;seen.add(name);add(name,e.value.normalized);}}
      for(final g in s.additional.values){if(g.valid){for(final e in g.normalized.entries){
        if(seen.add(e.key))add(e.key,e.value);
      }}}
    }
    const display=['1','X','2','GOAL','OVER 1.5','OVER 2.5','OVER 3.5','UNDER 4.5','CASA SEGNA','OSPITE SEGNA','CASA OVER 1.5','OSPITE OVER 1.5'];
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Sintesi delle quote · ${latest.length} bookmaker',style:const TextStyle(fontWeight:FontWeight.bold)),
      const Text('Probabilità implicite normalizzate · dispersione tra fonti, non previsione o intervallo di confidenza.'),
      const SizedBox(height:8),
      for(final name in display)if(values.containsKey(name))...[
        Row(children:[Expanded(child:Text(name)),Text(values[name]!.length==1?_pct(values[name]!.single):
          '${_pct(values[name]!.reduce((a,b)=>math.min(a,b)))} – ${_pct(values[name]!.reduce((a,b)=>math.max(a,b)))}')]),
        Text('${values[name]!.length} fonti',style:Theme.of(context).textTheme.bodySmall),
        const SizedBox(height:4),
      ],
      const Divider(),
      const Text('Incroci matematici per fonte',style:TextStyle(fontWeight:FontWeight.bold)),
      Text('${latest.where((b)=>b.informative).length} fonti informative; ${latest.where((b)=>!b.consistent).length} discordanti.'),
      for(final name in _summaryTargets)if(latest.any((b)=>b.informative&&b.ranges.containsKey(name)))...[
        const SizedBox(height:8),Text(name,style:const TextStyle(fontWeight:FontWeight.w500)),
        for(final b in latest)if(b.informative&&b.ranges.containsKey(name))
          Text('${b.snapshot.bookmaker}: ${_pct(b.ranges[name]!.lower)} – ${_pct(b.ranges[name]!.upper)}${b.expanded.marginEnvelope?' · margine':''}'),
      ],
      if(observations.isNotEmpty)...[
        const SizedBox(height:8),
        SavePersonalResearchButton(observations:observations),
        const Text('Salva fino a 50 osservazioni della sintesi; i dettagli restano consultabili.'),
      ],
      const Text('La verifica storica resta separata: nessuna frequenza storica viene dedotta da queste sole quote.'),
    ])));
  }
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
                ' · '+_results[m.fixtureId]!.sources.toString()+' fonti'),
              leading:Icon(_results[m.fixtureId]!.informative?Icons.analytics_outlined:Icons.info_outline),
              trailing:const Icon(Icons.chevron_right),
              onTap:()=>_open(m,_results[m.fixtureId]!),
            )),
      ]));
  }
  void _open(MatchModel match,_FixtureStudy result){
    Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>Scaffold(
      appBar:AppBar(title:Text(match.homeTeam+' – '+match.awayTeam)),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        Text(_competition(match)),Text(result.status),
        if(result.books.isNotEmpty)_summary(result,match),
        ExpansionTile(title:const Text('Diagnostica del feed'),children:[Text(result.diagnostic)]),
        if(result.sources>result.books.length)Text('Mostrate ${result.books.length} fonti su ${result.sources}.'),
        for(final b in result.books)Card(child:ExpansionTile(
          title:Text(b.snapshot.bookmaker),
          subtitle:Text(!b.consistent?'Vincoli discordanti':b.expanded.marginEnvelope?'Intervalli con ipotesi sul margine':b.informative?'Incroci disponibili':'Dati parziali'),
          children:[_snapshot(b,match)])),
      ]))));
  }
  Widget _snapshot(_BookStudy b,MatchModel match){
    final s=b.snapshot,study=b.base,expanded=b.expanded,ranges=b.ranges,consistent=b.consistent;
    return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('${s.bookmaker} #${s.bookmakerId}',style:const TextStyle(fontWeight:FontWeight.bold)),
        Text('Feed: ${s.updatedAt.toLocal().toString().substring(0,16)} · ${s.pairs.length}/4 coppie'),
        for(final m in IntermarketMarket.values)...[
          const Divider(),
          Text(_label(m)),
          if(s.pairs[m] case final pair?)
            Text('${pair.yes.toStringAsFixed(2)} / ${pair.no.toStringAsFixed(2)} · ${_pct(pair.normalized)}')
          else const Text('Coppia mancante o ambigua'),
        ],
        const Divider(),
        if(s.additional.isNotEmpty)...[
          const Text('Mercati aggiuntivi completi',style:TextStyle(fontWeight:FontWeight.bold)),
          for(final g in s.additional.entries)Text(g.key+' · '+g.value.odds.map((q)=>q.toStringAsFixed(2)).join(' / ')),
          Text('Esiti normalizzati disponibili: '+expanded.inputs.toString()),
          if(expanded.unavailable!=null)Text(expanded.unavailable!,style:const TextStyle(color:Colors.amberAccent))
          else ...[
            Text(expanded.marginEnvelope?'Intervalli esterni con ipotesi di margine non negativo per esito; non sono previsioni, intervalli di confidenza o prova di fattibilità globale.':'Intervalli esterni deducibili: non sono stime puntuali né verifica globale di fattibilità.'),
            for(final e in expanded.ranges.entries)Padding(padding:const EdgeInsets.symmetric(vertical:3),
              child:Row(children:[Expanded(child:Text(e.key)),Text(_pct(e.value.lower)+' – '+_pct(e.value.upper))])),
          ],
          const Divider(),
        ],
        if(b.groups<2)const Text('Un solo gruppo completo: non costituisce un incrocio tra mercati.'),
        if(study.unavailable!=null)Text('Analisi esatta di base: ${study.unavailable!}',style:const TextStyle(color:Colors.amberAccent)),
        if(!consistent)const Text('Contraddizioni nei vincoli: salvataggio sospeso.',style:TextStyle(color:Colors.amberAccent)),
        if(study.coherent&&consistent&&!expanded.marginEnvelope)...[
          const Text('Vincoli matematici compatibili',style:TextStyle(fontWeight:FontWeight.bold)),
          for(final entry in study.ranges.entries)
            Padding(padding:const EdgeInsets.symmetric(vertical:4),
              child:Row(children:[Expanded(child:Text(entry.key)),
                Text((entry.value.upper-entry.value.lower).abs()<1e-8?_pct(entry.value.lower):
                  '${_pct(entry.value.lower)} – ${_pct(entry.value.upper)}')])),
          const Text('Intervalli condizionati alle quote normalizzate: non sono intervalli di confidenza. Un 2-0 esatto non è identificabile con questi soli mercati.'),
        ],
          if(b.informative)SavePersonalResearchButton(observations:[
            for(final e in ranges.entries.take(50))PersonalResearchObservation(
              fixtureId:s.fixtureId.toString(),
              match:match.homeTeam+' – '+
                match.awayTeam,
              market:e.key,method:expanded.marginEnvelope?'IntermarketMargin':'Intermarket',bookmaker:s.bookmaker,
              country:match.country,
              league:match.league,
              kickoffAt:DateTime.parse(match.date),
              quotedAt:s.updatedAt,lower:e.value.lower,upper:e.value.upper),
          ]),
      ])));
  }
}
