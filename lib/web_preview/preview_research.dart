import 'package:flutter/material.dart';
import 'native_quote_diagnostic.dart';

/// Deliberately fictitious teams, odds and historical counts.
/// No API, persistence, real fixtures, advice or actual forecast.
class PreviewFixture {
  final String id, home, away, competition, time;
  final int day;
  final List<double>? odds;
  final List<int>? historical;
  final int days;
  const PreviewFixture(this.id,this.home,this.away,this.competition,this.time,
    this.day,this.odds,this.historical,this.days);
  String get label=>'$home – $away';
  int get samples=>historical?.fold<int>(0,(a,b)=>a+b)??0;
  bool get sufficient=>historical!=null&&historical!.length==3&&
    historical!.every((n)=>n>=0)&&samples>=100&&days>=30;
  List<double>? get baseline{
    final q=odds;
    if(q==null||q.length!=3||q.any((x)=>!x.isFinite||x<=1))return null;
    final inv=q.map((x)=>1/x).toList();
    final total=inv.reduce((a,b)=>a+b);
    if(total<1-1e-6||total>1.5)return null;
    return inv.map((x)=>x/total).toList();
  }
  List<double>? get frequency=>sufficient&&historical!=null?
    historical!.map((n)=>n/samples).toList():null;
}
const previewFixtures=[
  PreviewFixture('demo-a','Aurora FC','Borgo FC','Lega dimostrativa A','15:00',0,
    [2.10,3.30,3.60],[72,44,44],38),
  PreviewFixture('demo-b','Porto Blu','Stella Verde','Lega dimostrativa A','18:00',0,
    [1.70,3.80,5.00],[25,10,8],14),
  PreviewFixture('demo-c','Città Nord','Valle Sud','Lega dimostrativa B','20:45',0,null,null,0),
  PreviewFixture('demo-d','Riva FC','Collina FC','Lega dimostrativa B','17:30',1,
    [2.75,3.20,2.50],[48,42,60],35),
];

class PreviewCalendar extends StatefulWidget {
  final ValueChanged<PreviewFixture> onOpen;
  const PreviewCalendar({super.key,required this.onOpen});
  @override
  State<PreviewCalendar> createState()=>_PreviewCalendarState();
}
class _PreviewCalendarState extends State<PreviewCalendar>{
  int _day=0;
  String _league='';
  String _query='';
  @override
  Widget build(BuildContext context){
    final rows=previewFixtures.where((r)=>r.day==_day&&
      (_league.isEmpty||r.competition==_league)&&
      r.label.toLowerCase().contains(_query.trim().toLowerCase())).toList();
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Calendario partite',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const Text('Esempi inventati · non corrispondono al calendario reale.'),
      const SizedBox(height:12),
      Wrap(spacing:8,children:[
        for(var i=0;i<2;i++)ChoiceChip(label:Text(i==0?'Giorno demo 1':'Giorno demo 2'),
          selected:_day==i,onSelected:(_)=>setState(()=>_day=i)),
      ]),
      DropdownButton<String>(isExpanded:true,value:_league,
        items:const [
          DropdownMenuItem(value:'',child:Text('Tutte le competizioni')),
          DropdownMenuItem(value:'Lega dimostrativa A',child:Text('Lega dimostrativa A')),
          DropdownMenuItem(value:'Lega dimostrativa B',child:Text('Lega dimostrativa B')),
        ],onChanged:(v)=>setState(()=>_league=v??'')),
      TextField(key:const Key('web-demo-search'),onChanged:(v)=>setState(()=>_query=v),
        decoration:const InputDecoration(labelText:'Cerca squadra demo',prefixIcon:Icon(Icons.search))),
      const SizedBox(height:12),
      Text('${rows.length} partite dimostrative'),
      if(rows.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('Nessuna partita corrisponde ai filtri.')),
      for(final r in rows)Card(child:ListTile(
        title:Text(r.label),subtitle:Text('${r.time} · ${r.competition}\n'
          '${r.odds==null?'Quote mancanti':'Terna dimostrativa disponibile'}'),
        trailing:const Icon(Icons.chevron_right),onTap:()=>widget.onOpen(r))),
    ]);
  }
}

class PreviewQuoteStudy extends StatefulWidget{
  final PreviewFixture? initial;
  final ValueChanged<PreviewFixture>? onFixtureChanged;
  const PreviewQuoteStudy({super.key,this.initial,this.onFixtureChanged});
  @override
  State<PreviewQuoteStudy> createState()=>_PreviewQuoteStudyState();
}
class _PreviewQuoteStudyState extends State<PreviewQuoteStudy>{
  late PreviewFixture _selected;
  @override
  void initState(){super.initState();_selected=widget.initial??previewFixtures.first;}
  String _pct(double p)=>'${(100*p).toStringAsFixed(1)}%';
  @override
  Widget build(BuildContext context){
    final r=_selected;
    final p=r.baseline;
    final f=r.frequency;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Confronto indipendente 1X2',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const _NativeResearchCheck(intermarket:false),
      const Text('Solo simulazione di interfaccia: quote, conteggi e risultati storici inventati. Non usare per decisioni reali.'),
      const SizedBox(height:12),
      DropdownButton<String>(key:const Key('web-demo-fixture'),isExpanded:true,value:r.id,
        items:[for(final item in previewFixtures)
          DropdownMenuItem(value:item.id,child:Text(item.label,overflow:TextOverflow.ellipsis))],
        onChanged:(v){if(v!=null){setState(()=>_selected=previewFixtures.firstWhere((x)=>x.id==v));widget.onFixtureChanged?.call(_selected);}}),
      if(p==null)const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('Terna mancante: nessuna analisi.')))
      else Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(r.label,style:const TextStyle(fontWeight:FontWeight.bold)),
          const Text('Fonte: bookmaker dimostrativo'),
          Text('Quote demo: ${r.odds!.map((q)=>q.toStringAsFixed(2)).join(' / ')}'),
          Text('Campione demo: ${r.samples} partite · ${r.days} giorni'),
          if(f==null)const Text('Campione insufficiente: frequenze non mostrate.'),
          const SizedBox(height:12),
          const Text('Mercato (grigio) · frequenza demo (verde)'),
          for(var i=0;i<3;i++) ...[
            const SizedBox(height:10),
            Text('${['1','X','2'][i]} · ${_pct(p[i])}${f==null?'':' / ${_pct(f[i])}'}'),
            LinearProgressIndicator(value:p[i],color:Colors.grey),
            if(f!=null) ...[
              const SizedBox(height:4),
              LinearProgressIndicator(value:f[i],color:const Color(0xFF34D399)),
              Text('Scostamento descrittivo: ${((f[i]-p[i])*100).toStringAsFixed(1)} pp'),
            ],
          ],
        ]))),
      const SizedBox(height:12),
      const Card(child:Padding(padding:EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Monitoraggio prospettico',style:TextStyle(fontWeight:FontWeight.bold)),
          Text('Osservazioni reali: 0 · Risultati verificati: 0'),
          Text('Brier mercato / candidato: N/D'),
          Text('Evidenza insufficiente'),
          Text('Nessuna registrazione o verifica automatica attiva nell’anteprima.'),
        ]))),
    ]);
  }
}


/// W09: descriptive contingency table for fictional binary events.
/// The counts represent the same observations, not two independent samples.
/// No estimates for real events, odds ingestion, ranking or recommendations.
class DemoJointStudy {
  final int both,onlyA,onlyB,neither,days;
  const DemoJointStudy(this.both,this.onlyA,this.onlyB,this.neither,this.days);
  int get total=>both+onlyA+onlyB+neither;
  bool get valid=>[both,onlyA,onlyB,neither,days].every((n)=>n>=0);
  bool get sufficient=>valid&&total>=100&&days>=30;
  double? get joint=>sufficient?both/total:null;
  double? get marginalA=>sufficient?(both+onlyA)/total:null;
  double? get marginalB=>sufficient?(both+onlyB)/total:null;
  double? get independenceReference=>sufficient?marginalA!*marginalB!:null;
  double? get difference=>sufficient?joint!-independenceReference!:null;
}
const demoJointStudies=<String,DemoJointStudy>{
  'demo-a':DemoJointStudy(40,20,20,20,38),
  'demo-b':DemoJointStudy(8,10,7,10,14),
  'demo-d':DemoJointStudy(20,30,30,20,35),
};
class PreviewIntermarket extends StatefulWidget {
  final PreviewFixture? initial;
  final ValueChanged<PreviewFixture>? onFixtureChanged;
  const PreviewIntermarket({super.key,this.initial,this.onFixtureChanged});
  @override
  State<PreviewIntermarket> createState()=>_PreviewIntermarketState();
}
class _PreviewIntermarketState extends State<PreviewIntermarket>{
  late PreviewFixture _selected;
  @override
  void initState(){super.initState();_selected=widget.initial??previewFixtures.first;}
  String _pct(double p)=>'${(100*p).toStringAsFixed(1)}%';
  @override
  Widget build(BuildContext context){
    final study=demoJointStudies[_selected.id];
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Confronto tra mercati',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const _NativeResearchCheck(intermarket:true),
      const Text('Esercizio statistico con eventi astratti A e B e conteggi inventati. Non sono mercati reali né previsioni.'),
      const SizedBox(height:12),
      DropdownButton<String>(key:const Key('web-intermarket-fixture'),isExpanded:true,value:_selected.id,
        items:[for(final f in previewFixtures)
          DropdownMenuItem(value:f.id,child:Text(f.label,overflow:TextOverflow.ellipsis))],
        onChanged:(v){if(v!=null){setState(()=>_selected=previewFixtures.firstWhere((f)=>f.id==v));widget.onFixtureChanged?.call(_selected);}}),
      if(study==null||!study.valid)
        const Card(child:ListTile(title:Text('Dati congiunti mancanti'),subtitle:Text('Nessuna analisi disponibile.')))
      else Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Campione demo: ${study.total} osservazioni · ${study.days} giorni'),
          if(!study.sufficient)
            const Text('Campione insufficiente: confronto non calcolato.')
          else ...[
            const SizedBox(height:12),
            const Text('Tabella delle frequenze congiunte',style:TextStyle(fontWeight:FontWeight.bold)),
            Table(defaultVerticalAlignment:TableCellVerticalAlignment.middle,
              children:[
                const TableRow(children:[Text(''),Text('B sì'),Text('B no')]),
                TableRow(children:[const Text('A sì'),Text('${study.both}'),Text('${study.onlyA}')]),
                TableRow(children:[const Text('A no'),Text('${study.onlyB}'),Text('${study.neither}')]),
              ]),
            const SizedBox(height:16),
            Text('Frequenza congiunta demo: ${_pct(study.joint!)}'),
            LinearProgressIndicator(value:study.joint),
            const SizedBox(height:8),
            Text('Riferimento di indipendenza: ${_pct(study.independenceReference!)}'),
            LinearProgressIndicator(value:study.independenceReference,color:Colors.grey),
            const SizedBox(height:8),
            Text('Scostamento descrittivo: ${(study.difference!*100).toStringAsFixed(1)} pp'),
          ],
        ]))),
      const SizedBox(height:12),
      const Card(child:Padding(padding:EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Validazione indipendente',style:TextStyle(fontWeight:FontWeight.bold)),
          Text('Osservazioni reali verificate: 0'),
          Text('Evidenza insufficiente per conclusioni reali.'),
          Text('La differenza descrittiva non dimostra causalità, significatività o capacità predittiva.'),
        ]))),
    ]);
  }
}


/// W17: technical diagnostic separate from existing fictional research panels.
class _NativeResearchCheck extends StatefulWidget {
  final bool intermarket;
  const _NativeResearchCheck({required this.intermarket});
  @override
  State<_NativeResearchCheck> createState()=>_NativeResearchCheckState();
}
class _NativeResearchCheckState extends State<_NativeResearchCheck>{
  String? _result;
  List<String> _details=const [];
  bool _negativeCase=false;
  String _pct(double p)=>'${(p*100).toStringAsFixed(1)}%';
  @override
  Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(12),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Codice originale B91 · verifica offline'),
      const Text('Input fissi inventati, indipendenti dalla partita selezionata e dai motori AI.'),
      CheckboxListTile(contentPadding:EdgeInsets.zero,
        key:ValueKey(widget.intermarket?'intermarket-negative-case':'historical-negative-case'),
        title:Text(widget.intermarket?'Simula quote incompatibili':'Simula campione insufficiente'),
        value:_negativeCase,onChanged:(value)=>setState((){_negativeCase=value??false;_result=null;_details=const [];})),
      OutlinedButton(key:ValueKey(widget.intermarket?'native-intermarket-check':'native-historical-check'),
        onPressed:(){
          String message;
          final details=<String>[];
          try{
            if(widget.intermarket){
              final r=runIntermarketDiagnostic(incompatible:_negativeCase);
              message=r.base.coherent&&r.expanded.unavailable==null
                ?'Vincoli demo elaborati: ${r.expanded.inputs}. Nessuna stima reale.'
                :'Vincoli demo non coerenti.';
              if(r.base.coherent&&r.expanded.unavailable==null){
                for(final entry in r.summary.direct.entries){
                  details.add('Quota normalizzata · ${entry.key}: ${_pct(entry.value)}');
                }
                for(final entry in r.base.ranges.entries){
                  final lower=_pct(entry.value.lower),upper=_pct(entry.value.upper);
                  details.add('Vincolo · ${entry.key}: $lower – $upper');
                }
              }
            }else{
              final r=runHistoricalDiagnostic(insufficient:_negativeCase);
              message=r.candidate==null
                ?'Campione demo insufficiente: ${r.sampleSize} osservazioni · nessuna stima.'
                :'Campione inventato: ${r.sampleSize} osservazioni · ${r.days} giorni.';
              final frequency=r.frequency,candidate=r.candidate;
              if(frequency!=null&&candidate!=null){
                for(var i=0;i<3;i++){
                  final name=const ['1','X','2'][i];
                  details.add('$name · Quota normalizzata: ${_pct(r.baseline[i])}');
                  details.add('$name · Frequenza sintetica: ${_pct(frequency[i])}');
                  details.add('$name · Stima sperimentale: ${_pct(candidate[i])}');
                }
              }
            }
          }catch(_){message='Verifica tecnica non riuscita.';details.clear();}
          setState((){_result=message;_details=List.unmodifiable(details);});
        },child:const Text('Verifica laboratorio originale')),
      if(_result!=null)Text(_result!),
      if(_details.isNotEmpty)ExpansionTile(
        key:ValueKey(widget.intermarket?'native-intermarket-details':'native-historical-details'),
        tilePadding:EdgeInsets.zero,
        title:const Text('Dettagli matematici sintetici'),
        children:[
          Text(widget.intermarket
            ?'Intervalli compatibili con le quote inventate, non probabilità calibrate di risultati reali.'
            :'Frequenze inventate e stime sperimentali: non evidenza storica reale.'),
          for(final detail in _details)Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Text(detail)),
        ]),
    ])));
}
