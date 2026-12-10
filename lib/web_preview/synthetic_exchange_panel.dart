import 'dart:convert';
import 'package:flutter/material.dart';
import 'synthetic_engine_exchange.dart';

/// W24C: invented protocol test vector, NOT outputs of the B91 models.
/// The native pipeline is exercised separately in W24A/B tests.
SyntheticEngineExchange loadSyntheticExchangeExample(){
  Map<String,double> row(double h,double d,double a,double over15,double over25,double goal)=> {
    '1':h,'X':d,'2':a,'1X':h+d,'X2':d+a,'12':h+a,
    'OVER 1.5':over15,'UNDER 1.5':1-over15,
    'OVER 2.5':over25,'UNDER 2.5':1-over25,
    'GOAL':goal,'NO GOAL':1-goal,
  };
  final smart=row(.4,.3,.3,.7,.5,.5);
  final diego=row(.5,.2,.3,.8,.6,.6);
  final sim=row(.45,.25,.3,.75,.55,.55);
  final at=DateTime.utc(2030,1,1);
  return SyntheticEngineExchange.decode(jsonEncode({
    'schema':SyntheticEngineExchange.schema,'source':'synthetic-only',
    'fixtureId':900000001,'asOf':at.toIso8601String(),
    'simulatorInputSource':'diego','allowedForLiveSelection':false,'evidenceQualified':false,
    'values':{'smartBet':smart,'diego':diego,'simulator':sim,
      'meta':{for(final m in SyntheticEngineExchange.markets)
        m:smart[m]!*.5+diego[m]!*.375+sim[m]!*.125}},
  }),expectedFixtureId:900000001,expectedAsOf:at);
}

class SyntheticExchangePanel extends StatefulWidget {
  const SyntheticExchangePanel({super.key});
  @override
  State<SyntheticExchangePanel> createState()=>_SyntheticExchangePanelState();
}
class _SyntheticExchangePanelState extends State<SyntheticExchangePanel>{
  SyntheticEngineExchange? _packet;
  bool _failed=false;
  String _market='1';
  @override
  Widget build(BuildContext context){
    final packet=_packet;
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Collaudo scambio quattro motori',style:TextStyle(fontWeight:FontWeight.bold)),
        const Text('Vettore inventato per testare il formato: non è un risultato dei motori B91 né un pronostico. Separato dalla partita selezionata.'),
        OutlinedButton(key:const Key('synthetic-exchange-load'),onPressed:(){
          try{
            final sample=loadSyntheticExchangeExample();
            setState((){_packet=sample;_failed=false;_market='1';});
          }catch(_){setState((){_packet=null;_failed=true;});}
        },child:const Text('Verifica pacchetto di esempio')),
        if(_failed)const Text('Pacchetto non valido: risultati non disponibili.'),
        if(packet!=null)...[
          const Text('12 mercati · schema verificato · solo test'),
          DropdownButton<String>(key:const Key('synthetic-exchange-market'),
            isExpanded:true,value:_market,
            items:[for(final m in SyntheticEngineExchange.markets)
              DropdownMenuItem(value:m,child:Text(m))],
            onChanged:(m){if(m!=null)setState(()=>_market=m);}),
          for(final entry in const {'smartBet':'SmartBet','diego':'Diego',
              'simulator':'Simulatore','meta':'Meta'}.entries)
            Text('${entry.value} · ${(packet.values[entry.key]![_market]!*100).toStringAsFixed(1)}%',
              key:ValueKey('synthetic-exchange-${entry.key}')),
          const Text('Simulatore: dipendenza Diego · Meta: ombra · nessuna evidenza storica o selezione.'),
        ],
      ])));
  }
}
