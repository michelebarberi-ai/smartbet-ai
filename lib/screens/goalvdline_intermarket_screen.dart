import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../models/match_model.dart';
import '../services/goalvdline_intermarket.dart';
import '../services/goalvdline_intermarket_constraints.dart';
import '../services/goalvdline_prematch_eligibility.dart';
import '../services/odds_service.dart';
import '../services/personal_coupon_store.dart';
import '../widgets/save_personal_research_button.dart';

class GoalVdLineIntermarketScreen extends StatefulWidget {
  final List<MatchModel> matches;
  final bool italianOnly;
  const GoalVdLineIntermarketScreen({super.key,required this.matches,required this.italianOnly});
  @override
  State<GoalVdLineIntermarketScreen> createState()=>_IntermarketState();
}
class _IntermarketState extends State<GoalVdLineIntermarketScreen>{
  int? _id;
  bool _busy=false;
  String? _message;
  List<IntermarketSnapshot> _snapshots=[];
  @override
  void initState(){super.initState();if(widget.matches.isNotEmpty)_id=widget.matches.first.fixtureId;}
  Future<void> _analyze()async{
    if(_busy||_id==null)return;
    final match=widget.matches.firstWhere((m)=>m.fixtureId==_id);
    setState((){_busy=true;_message=null;_snapshots=[];});
    try{
      if(!GoalVdLinePrematchEligibility.allows(match)){
        if(mounted)setState(()=>_message='Partita non più pre-match.');
        return;
      }
      final kickoff=DateTime.tryParse(match.date);
      if(kickoff==null){if(mounted)setState(()=>_message='Orario non verificabile.');return;}
      List<IntermarketSnapshot> usable(FixtureMarketOdds? data)=>
        (data?.intermarketSnapshots??const <IntermarketSnapshot>[])
          .where((s)=>s.usable(fixture:match.fixtureId,kickoff:kickoff,now:DateTime.now())).toList();
      var rows=usable(OddsService.peekCachedFixtureOdds(fixtureId:match.fixtureId,
        italianBookmakerOnly:widget.italianOnly));
      if(!rows.any((s)=>s.complete)){
        rows=usable(await OddsService().getFixtureMarketOdds(fixtureId:match.fixtureId,
          italianBookmakerOnly:widget.italianOnly));
      }
      if(!mounted)return;
      setState((){_snapshots=rows;_message=rows.isEmpty?
        'Nessuna coppia completa recente disponibile nel feed.':null;});
    }catch(_){if(mounted)setState(()=>_message='Feed non disponibile; nessuna stima sostitutiva.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  String _pct(double p)=>'${(p*100).toStringAsFixed(1)}%';
  String _label(IntermarketMarket m)=>switch(m){
    IntermarketMarket.bothScore=>'Gol / No Gol',
    IntermarketMarket.over15=>'Over / Under 1.5',
    IntermarketMarket.homeScores=>'Casa segna / non segna',
    IntermarketMarket.awayScores=>'Ospite segna / non segna',
  };
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Quote Lab · Intermarket')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      const Text('Laboratorio indipendente: relazioni tra mercati della stessa partita. Non utilizza Quote Lab storico o motori AI.'),
      const SizedBox(height:12),
      DropdownButton<int>(isExpanded:true,value:_id,
        items:[for(final m in widget.matches)DropdownMenuItem(value:m.fixtureId,
          child:Text('${m.homeTeam} – ${m.awayTeam}',overflow:TextOverflow.ellipsis))],
        onChanged:_busy?null:(v)=>setState((){_id=v;_snapshots=[];_message=null;})),
      FilledButton.icon(onPressed:_busy||_id==null?null:_analyze,icon:const Icon(Icons.analytics_outlined),
        label:const Text('Studia relazioni tra quote')),
      if(_busy)const LinearProgressIndicator(),
      if(_message!=null)Text(_message!),
      const SizedBox(height:8),
      const Text('Quote dello stesso bookmaker e aggiornamento entro 4 ore. Normalizzazione proporzionale; non sono probabilità reali validate.'),
      for(final s in _snapshots.take(10))_snapshot(s),
      if(_snapshots.length>10)Text('Mostrate 10 fonti su ${_snapshots.length}, ordinate per completezza e data.'),
    ]));
  Widget _snapshot(IntermarketSnapshot s){
    final study=const GoalVdLineIntermarket().analyze(s);
    final expanded=const GoalVdLineIntermarketConstraints().analyze(s);
    // Never replace a sharper V1 bound with a wider V2 bound.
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
            const Text('Intervalli esterni deducibili: non sono stime puntuali né verifica globale di fattibilità.'),
            for(final e in expanded.ranges.entries)Padding(padding:const EdgeInsets.symmetric(vertical:3),
              child:Row(children:[Expanded(child:Text(e.key)),Text(_pct(e.value.lower)+' – '+_pct(e.value.upper))])),
          ],
          const Divider(),
        ],
        if(study.unavailable!=null)Text(study.unavailable!,style:const TextStyle(color:Colors.amberAccent)),
        if(!consistent)const Text('Contraddizioni nei vincoli: salvataggio sospeso.',style:TextStyle(color:Colors.amberAccent)),
        if(study.coherent&&consistent)...[
          const Text('Vincoli matematici compatibili',style:TextStyle(fontWeight:FontWeight.bold)),
          for(final entry in study.ranges.entries)
            Padding(padding:const EdgeInsets.symmetric(vertical:4),
              child:Row(children:[Expanded(child:Text(entry.key)),
                Text((entry.value.upper-entry.value.lower).abs()<1e-8?_pct(entry.value.lower):
                  '${_pct(entry.value.lower)} – ${_pct(entry.value.upper)}')])),
          const Text('Intervalli condizionati alle quote normalizzate: non sono intervalli di confidenza. Un 2-0 esatto non è identificabile con questi soli mercati.'),
        ],
          if(_id!=null&&consistent&&ranges.isNotEmpty)SavePersonalResearchButton(observations:[
            for(final e in ranges.entries.take(50))PersonalResearchObservation(
              fixtureId:s.fixtureId.toString(),
              match:widget.matches.firstWhere((m)=>m.fixtureId==s.fixtureId).homeTeam+' – '+
                widget.matches.firstWhere((m)=>m.fixtureId==s.fixtureId).awayTeam,
              market:e.key,method:'Intermarket',bookmaker:s.bookmaker,
              country:widget.matches.firstWhere((m)=>m.fixtureId==s.fixtureId).country,
              league:widget.matches.firstWhere((m)=>m.fixtureId==s.fixtureId).league,
              kickoffAt:DateTime.parse(widget.matches.firstWhere((m)=>m.fixtureId==s.fixtureId).date),
              quotedAt:s.updatedAt,lower:e.value.lower,upper:e.value.upper),
          ]),
      ])));
  }
}
