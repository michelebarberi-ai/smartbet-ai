import 'package:flutter/material.dart';
import 'preview_research.dart';
import 'native_core_diagnostic.dart';
import 'native_smartbet_diagnostic.dart';
import 'native_four_core_diagnostic.dart';
import 'synthetic_engine_exchange.dart';
import 'synthetic_exchange_panel.dart';

/// Synthetic display only; no actual models, no real forecasts.
class PreviewEngineRow {
  final String name;
  final double? value;
  const PreviewEngineRow(this.name,this.value);
  bool get available=>value!=null&&value!.isFinite&&value!>=0&&value!<=1;
}
const previewEngineNames=['SmartBet AI','Diego AI','Simulatore AI','Meta AI'];
const previewMarkets=['1','X','2','Over 1.5','Under 4.5','Gol'];
List<PreviewEngineRow> previewEngineRows(String fixtureId,String market){
  const cases=<String,Map<String,List<double?>>>{
    'demo-a':{
      '1':[.48,.42,.46,.45],'X':[.27,.30,.29,.29],'2':[.25,.28,.25,.26],
      'Over 1.5':[.76,.70,.74,.73],'Under 4.5':[.89,.84,.86,.86],
      'Gol':[.51,.64,.56,.57],
    },
    'demo-b':{'1':[.58,.55,null,null],'X':[.23,.25,null,null],
      '2':[.19,.20,null,null],'Over 1.5':[.72,null,null,null]},
    'demo-d':{'1':[.34,.33,.32,.33],'X':[.27,.30,.29,.29],
      '2':[.39,.37,.39,.38]},
  };
  final values=cases[fixtureId]?[market];
  return List.unmodifiable(List.generate(previewEngineNames.length,(i)=>
    PreviewEngineRow(previewEngineNames[i],values==null?null:values[i])));
}
/// W10: explicit synthetic handoff contract, not a production adapter.
/// A source identifier is mandatory for a dependent simulator.
/// Invalid or ambiguous records fail closed. No network or storage.
enum PreviewEngineId { smartBet, diego, simulator, meta }
enum PreviewSimulatorSource { smartBet, diego }
class PreviewEngineRecord {
  final PreviewEngineId id;
  final double? value;
  const PreviewEngineRecord(this.id,this.value);
}
class PreviewEnginePacket {
  final String fixtureId,market;
  final List<PreviewEngineRecord> records;
  final PreviewSimulatorSource? simulatorSource;
  PreviewEnginePacket(this.fixtureId,this.market,List<PreviewEngineRecord> records,
    {this.simulatorSource}):records=List.unmodifiable(records);
  bool get valid{
    if(!previewFixtures.any((f)=>f.id==fixtureId)||!previewMarkets.contains(market))return false;
    if(records.length!=PreviewEngineId.values.length||
      records.map((r)=>r.id).toSet().length!=PreviewEngineId.values.length)return false;
    if(records.any((r)=>r.value!=null&&(!r.value!.isFinite||r.value!<0||r.value!>1)))return false;
    final simulator=records.firstWhere((r)=>r.id==PreviewEngineId.simulator);
    final smart=records.firstWhere((r)=>r.id==PreviewEngineId.smartBet);
    final diego=records.firstWhere((r)=>r.id==PreviewEngineId.diego);
    final meta=records.firstWhere((r)=>r.id==PreviewEngineId.meta);
    if((simulator.value!=null)!=(simulatorSource!=null))return false;
    if(simulatorSource==PreviewSimulatorSource.smartBet&&smart.value==null)return false;
    if(simulatorSource==PreviewSimulatorSource.diego&&diego.value==null)return false;
    if(meta.value!=null&&(smart.value==null||diego.value==null))return false;
    return true;
  }
  List<PreviewEngineRow> get displayRows=>List.unmodifiable([
    for(final id in PreviewEngineId.values)
      PreviewEngineRow(previewEngineNames[id.index],valid?records.firstWhere((r)=>r.id==id).value:null),
  ]);
  int get primaryCoverage=>displayRows.take(2).where((r)=>r.available).length;
  bool get actualIntegrationEnabled=>false;
}
PreviewEnginePacket previewEnginePacket(String fixtureId,String market){
  final rows=previewEngineRows(fixtureId,market);
  return PreviewEnginePacket(fixtureId,market,[
    for(final id in PreviewEngineId.values)PreviewEngineRecord(id,rows[id.index].value),
  ],simulatorSource:rows[2].available?PreviewSimulatorSource.smartBet:null);
}
/// Spread excludes the aggregator and never imputes missing values.
double? previewSpread(List<PreviewEngineRow> rows){
  final values=rows.where((r)=>r.name!='Meta AI'&&r.available).map((r)=>r.value!).toList()..sort();
  return values.length<2?null:values.last-values.first;
}

class PreviewEngineComparison extends StatefulWidget {
  final PreviewFixture? initial;
  const PreviewEngineComparison({super.key,this.initial});
  @override
  State<PreviewEngineComparison> createState()=>_PreviewEngineComparisonState();
}
class _PreviewEngineComparisonState extends State<PreviewEngineComparison>{
  late PreviewFixture _fixture;
  String _market='1';
  NativeCoreDiagnostic? _diagnostic;
  NativeSmartBetDiagnostic? _smartDiagnostic;
  NativeFourCoreDiagnostic? _fourDiagnostic;
  SyntheticEngineExchange? _fourPacket;
  String _nativeMarket='1';
  bool _diagnosticFailed=false;
  @override
  void initState(){super.initState();_fixture=widget.initial??previewFixtures.first;}
  String _pct(double p)=>'${(p*100).toStringAsFixed(1)}%';
  @override
  Widget build(BuildContext context){
    final packet=previewEnginePacket(_fixture.id,_market);
    final rows=packet.displayRows;
    final coverage=rows.where((r)=>r.name!='Meta AI'&&r.available).length;
    final spread=previewSpread(rows);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Confronto motori AI',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const Text('Valori inventati per verificare la grafica. I quattro motori reali non sono collegati.'),
      const SizedBox(height:12),
      DropdownButton<String>(key:const Key('web-engine-fixture'),isExpanded:true,value:_fixture.id,
        items:[for(final f in previewFixtures)DropdownMenuItem(value:f.id,child:Text(f.label,overflow:TextOverflow.ellipsis))],
        onChanged:(v){if(v!=null)setState(()=>_fixture=previewFixtures.firstWhere((f)=>f.id==v));}),
      Wrap(spacing:8,runSpacing:4,children:[
        for(final market in previewMarkets)ChoiceChip(label:Text(market),selected:_market==market,
          onSelected:(_)=>setState(()=>_market=market)),
      ]),
      const SizedBox(height:16),
      LayoutBuilder(builder:(context,c){
        final columns=c.maxWidth>=620?2:1;
        final width=(c.maxWidth-12*(columns-1))/columns;
        return Wrap(spacing:12,runSpacing:12,children:[
          for(final row in rows)SizedBox(width:width,child:Card(child:Padding(
            padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(row.name,style:const TextStyle(fontWeight:FontWeight.bold)),
              Text(row.available?_pct(row.value!):'N/D',style:const TextStyle(fontSize:28)),
              if(row.available)LinearProgressIndicator(value:row.value,color:const Color(0xFF34D399)),
              Text(row.name=='Meta AI'?'Aggregatore · non indipendente':
                row.name=='Simulatore AI'?'Simulatore dipendente · nessun voto indipendente':
                row.available?'Stima dimostrativa':'Dato non disponibile'),
              if(row.name=='Simulatore AI'&&row.available)
                Text('Input demo: ${packet.simulatorSource==PreviewSimulatorSource.smartBet?'SmartBet AI':'Diego AI'}'),
            ])))),
        ]);
      }),
      const SizedBox(height:16),
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Copertura e divergenza',style:TextStyle(fontWeight:FontWeight.bold)),
        Text('Motori di base disponibili: $coverage/3'),
        Text('Fonti primarie disponibili: ${packet.primaryCoverage}/2'),
        Text(spread==null?'Scostamento non calcolabile':'Scostamento massimo demo: ${(spread*100).toStringAsFixed(1)} pp'),
        const Text('L’accordo non dimostra l’accuratezza. Nessun dato mancante viene sostituito.'),
        const Text('Validazione storica: N/D · Nessuna selezione ufficiale'),
      ]))),
      const SizedBox(height:8),
      const Card(child:ListTile(leading:Icon(Icons.lock_outline),
        title:Text('Integrazione reale non attiva'),
        subtitle:Text('Contratto demo: identificativo partita, mercato, fonte e valori mancanti. Nessun accesso allo storico del telefono, rete o credenziali.'))),
      const SizedBox(height:8),
      const Text('Formato tecnico offline: ${SyntheticEngineExchange.schema} · Nessun collegamento attivo.'),
      const SyntheticExchangePanel(),
      const Text('Quote Lab resta uno studio indipendente: non partecipa al confronto o all’aggregazione dei motori.'),
      const SizedBox(height:12),
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Verifica nuclei matematici B91',style:TextStyle(fontWeight:FontWeight.bold)),
        const Text('Test tecnico con input fissi inventati, separato dalle quattro schede. Nessuna analisi di partite reali.'),
        OutlinedButton(key:const Key('native-core-check'),onPressed:(){
          try{
            final result=runNativeCoreDiagnostic();
            final smart=runNativeSmartBetDiagnostic();
            final four=runNativeFourCoreDiagnostic(reverse:false,asOf:DateTime.utc(2030,1,1));
            final validated=validateNativeFourCoreDiagnostic(four);
            setState((){_diagnostic=result;_smartDiagnostic=smart;_fourDiagnostic=four;_fourPacket=validated;_nativeMarket='1';_diagnosticFailed=false;});
          }catch(_){setState((){_diagnostic=null;_smartDiagnostic=null;_fourDiagnostic=null;_fourPacket=null;_nativeMarket='1';_diagnosticFailed=true;});}
        },child:const Text('Verifica codice originale')),
        if(_diagnosticFailed)const Text('Verifica tecnica non riuscita.'),
        if(_smartDiagnostic!=null)...[
          Text('Nucleo SmartBet: Smart Score ${_smartDiagnostic!.score}',key:const Key('native-smartbet-score')),
          Text('1 / X / 2: ${_smartDiagnostic!.probabilities["home"]}% / ${_smartDiagnostic!.probabilities["draw"]}% / ${_smartDiagnostic!.probabilities["away"]}%'),
          const Text('Formule B91 su forma inventata; non riferite alla partita selezionata.'),
        ],
        if(_fourDiagnostic!=null)...[
          Text('Nucleo Meta: ${_fourDiagnostic!.meta.forecasts.length} mercati demo confrontati',key:const Key('native-meta-check')),
          const Text('Meta in ombra · senza storico · simulatore dipendente da Diego.'),
          const Text('Nessuna selezione ufficiale e nessuna analisi della partita selezionata.'),
          if(_fourPacket!=null)...[
            const Divider(),
            const Text('Risultati calcolati dai nuclei B91',style:TextStyle(fontWeight:FontWeight.bold)),
            const Text('Caso tecnico: Demo A – Demo B · dati inventati, calcoli originali.'),
            DropdownButton<String>(key:const Key('native-computed-market'),isExpanded:true,value:_nativeMarket,
              items:[for(final m in SyntheticEngineExchange.markets)DropdownMenuItem(value:m,child:Text(m))],
              onChanged:(m){if(m!=null)setState(()=>_nativeMarket=m);}),
            for(final e in const {'smartBet':'SmartBet','diego':'Diego','simulator':'Simulatore','meta':'Meta'}.entries)...[
              Text('${e.value} · ${_pct(_fourPacket!.values[e.key]![_nativeMarket]!)}',key:ValueKey('native-computed-${e.key}')),
              LinearProgressIndicator(value:_fourPacket!.values[e.key]![_nativeMarket]!,color:const Color(0xFF34D399)),
              const SizedBox(height:8),
            ],
            Text('Scostamento SmartBet / Diego: ${_fourDiagnostic!.meta.forecasts.singleWhere((f)=>f.market==_nativeMarket).disagreementPoints.toStringAsFixed(1)} pp',key:const Key('native-computed-gap')),
            Text(_fourDiagnostic!.meta.forecasts.singleWhere((f)=>f.market==_nativeMarket).disagreementPoints>=20?'Divergenza elevata · Meta in ombra':'Confronto esplorativo · Meta in ombra'),
            const Text('Accordo non equivale ad accuratezza. Nessuna evidenza storica.'),
          ],
        ],
        if(_diagnostic!=null)...[
          Text('Nucleo Diego: ${_diagnostic!.diegoCore.simulations} simulazioni demo completate'),
          Text('Nucleo Poisson: ${_diagnostic!.simulatorCore.exactScores.length} celle di punteggio calcolate'),
          const Text('Il simulatore usa gli xG del nucleo Diego. Nessun esito indipendente aggiuntivo.'),
        ],
      ]))),

    ]);
  }
}
