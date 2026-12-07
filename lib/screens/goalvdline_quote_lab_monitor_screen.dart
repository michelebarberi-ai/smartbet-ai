import 'package:flutter/material.dart';
import '../services/goalvdline_quote_lab_monitor.dart';
import '../services/goalvdline_quote_lab_monitor_resolver.dart';

class GoalVdLineQuoteLabMonitorScreen extends StatefulWidget {
  const GoalVdLineQuoteLabMonitorScreen({super.key});
  @override
  State<GoalVdLineQuoteLabMonitorScreen> createState()=>_MonitorState();
}
class _MonitorState extends State<GoalVdLineQuoteLabMonitorScreen>{
  final _monitor=GoalVdLineQuoteLabMonitor.instance;
  bool _enabled=false,_busy=true;
  String? _message;
  List<QuoteLabMonitorRow> _rows=[];
  @override
  void initState(){super.initState();_refresh();}
  Future<void> _refresh({bool? enable})async{
    if(mounted)setState(()=>_busy=true);
    try{
      if(enable!=null)await _monitor.setEnabled(enable);
      final enabled=await _monitor.enabled();
      final message=enabled?await GoalVdLineQuoteLabMonitorResolver().refresh():null;
      final rows=await _monitor.read();
      if(mounted)setState((){_enabled=enabled;_rows=rows;_message=message;});
    }catch(_){if(mounted)setState(()=>_message='Archivio non leggibile. Nessun dato sostituito.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  String _accuracy(int hits,int n)=>n==0?'N/D':'${(100*hits/n).toStringAsFixed(1)}% ($hits/$n)';
  String _metric(double? x)=>x?.toStringAsFixed(4)??'N/D';
  Widget _line(String name,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:4),
    child:Row(children:[Expanded(child:Text(name)),Text(value)]));
  @override
  Widget build(BuildContext context){
    final stats=QuoteLabMonitorStats.evaluate(_rows);
    return Scaffold(appBar:AppBar(title:const Text('Monitoraggio Quote Lab')),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        SwitchListTile(value:_enabled,onChanged:_busy?null:(v)=>_refresh(enable:v),
          title:const Text('Registro prospettico locale'),
          subtitle:const Text('Attiva solo se hai il diritto di conservare e studiare quote e risultati del feed. Salva le analisi future sul dispositivo; nessun invio al server. Disattivare sospende acquisizione e verifiche.')),
        if(_busy)const LinearProgressIndicator(),
        if(_message!=null)Text(_message!),
        OutlinedButton(onPressed:_busy||!_enabled?null:()=>_refresh(),child:const Text('Verifica risultati')),
        const Text('Aggiornamento all’apertura, massimo 20 partite concluse per richiesta, pausa 15 minuti. Solo risultati regolamentari; nessuna analisi dei motori.'),
        const SizedBox(height:12),
        Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
          _line('Partite registrate','${stats.registered}'),
          _line('Risultati verificati','${stats.resolved}'),
          _line('Confronti appaiati','${stats.compared}'),
          _line('Giorni distinti','${stats.days}'),
          _line('Copertura su verificati',_accuracy(stats.compared,stats.resolved)),
          const Divider(),
          _line('Favorito mercato',_accuracy(stats.marketHits,stats.rankCompared)),
          _line('Candidato Quote Lab',_accuracy(stats.candidateHits,stats.rankCompared)),
          _line('Frequenza storica grezza',_accuracy(stats.historicalHits,stats.historicalCompared)),
          const Text('I pareggi al massimo sono esclusi dalle classifiche; Brier usa tutte le terne appaiate.'),
          const Divider(),
          _line('Brier mercato',_metric(stats.marketBrier)),
          _line('Brier candidato',_metric(stats.candidateBrier)),
          _line('Brier storico grezzo',_metric(stats.historicalBrier)),
          const Text('Brier più basso = errore probabilistico minore. Il candidato combina storico e mercato con riduzione prefissata.'),
          _line('Casi divergenti','${stats.different}'),
          _line('Candidato nei divergenti',_accuracy(stats.differentCandidateHits,stats.different)),
          _line('Mercato nei divergenti',_accuracy(stats.differentMarketHits,stats.different)),
          Text(stats.minimumEvidence?'Soglia minima raggiunta; non prova ancora un vantaggio stabile.':'Evidenza insufficiente: almeno 100 confronti su 30 giorni.',
            style:const TextStyle(color:Colors.amberAccent)),
          const Text('Confronto esplorativo tra fonte attuale e archivio Pinnacle. Nessun effetto sulle selezioni ufficiali.'),
        ]))),
        const SizedBox(height:12),
        const Text('Fascia della quota minima del mercato',style:TextStyle(fontWeight:FontWeight.bold)),
        for(final band in QuoteLabMonitorStats.bands)
          _band(band,QuoteLabMonitorStats.evaluate(_rows.where((r)=>QuoteLabMonitorStats.band(r)==band))),
        const SizedBox(height:12),
        Text('Ultime osservazioni (${_rows.length})',style:const TextStyle(fontWeight:FontWeight.bold)),
        for(final r in _rows.reversed.take(50))
          Card(child:ListTile(title:Text(r.label),subtitle:Text('${r.bookmaker} · ${r.kickoff.toLocal().toString().substring(0,16)}\n'
            '${r.outcome==null?'In attesa':"${r.home}–${r.away} · esito ${['1','X','2'][r.outcome!]}"} · ${r.candidate==null?'Campione insufficiente':'Candidato disponibile'}'))),
      ]));
  }
  Widget _band(String band,QuoteLabMonitorStats s)=>Card(child:Padding(padding:const EdgeInsets.all(10),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('$band · ${s.compared} confronti / ${s.days} giorni'),
      _line('Mercato / candidato','${_metric(s.marketBrier)} / ${_metric(s.candidateBrier)}'),
      _line('Favorito mercato',_accuracy(s.marketHits,s.rankCompared)),
      _line('Candidato',_accuracy(s.candidateHits,s.rankCompared)),
      if(!s.minimumEvidence)const Text('Campione non conclusivo'),
    ])));
}
