import 'package:flutter/material.dart';

const _night=Color(0xFF0B1929);
const _panel=Color(0xFF152C40);
const _emerald=Color(0xFF34D399);
const _titles=['Dashboard','Calendario','Quote Lab','Motori AI','Storico','Impostazioni'];
const _icons=[Icons.dashboard_outlined,Icons.calendar_month_outlined,Icons.insights,
  Icons.psychology_outlined,Icons.history,Icons.settings_outlined];

class GoalVdLineWebPreview extends StatelessWidget{
  const GoalVdLineWebPreview({super.key});
  @override
  Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,
    title:'GoalVdLine Web — anteprima',
    theme:ThemeData(useMaterial3:true,brightness:Brightness.dark,
      scaffoldBackgroundColor:_night,
      colorScheme:ColorScheme.fromSeed(seedColor:_emerald,brightness:Brightness.dark),
      cardColor:_panel),
    home:const _PreviewShell(),
  );
}

class _PreviewShell extends StatefulWidget{
  const _PreviewShell();
  @override
  State<_PreviewShell> createState()=>_PreviewShellState();
}
class _PreviewShellState extends State<_PreviewShell>{
  int _section=0;
  void _select(int index)=>setState(()=>_section=index);
  @override
  Widget build(BuildContext context){
    final wide=MediaQuery.sizeOf(context).width>=900;
    return Scaffold(
      appBar:AppBar(backgroundColor:_night,
        title:const Text('GoalVdLine Web',style:TextStyle(color:_emerald,fontWeight:FontWeight.bold)),
        actions:const [Padding(padding:EdgeInsets.only(right:16),child:Chip(label:Text('Anteprima locale')))]),
      drawer:wide?null:Drawer(child:SafeArea(child:ListView(children:[
        const Padding(padding:EdgeInsets.all(20),child:Text('GoalVdLine AI',style:TextStyle(fontSize:22,color:_emerald))),
        for(var i=0;i<_titles.length;i++)
          ListTile(leading:Icon(_icons[i]),title:Text(_titles[i]),selected:_section==i,
            onTap:(){_select(i);Navigator.pop(context);}),
      ]))),
      body:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(wide) ...[
          NavigationRail(extended:true,backgroundColor:_panel,
            selectedIndex:_section,onDestinationSelected:_select,
            destinations:[for(var i=0;i<_titles.length;i++)
              NavigationRailDestination(icon:Icon(_icons[i]),label:Text(_titles[i]))]),
          const VerticalDivider(width:1),
        ],
        Expanded(child:SingleChildScrollView(
          key:ValueKey(_section),padding:EdgeInsets.all(wide?28:16),
          child:Align(alignment:Alignment.topCenter,child:ConstrainedBox(
            constraints:const BoxConstraints(maxWidth:1120),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(_titles[_section],style:Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height:8),
              const Text('Prototipo senza collegamento ai dati reali. Nessun pronostico, account o sincronizzazione attivi.',
                style:TextStyle(color:Colors.white70)),
              const SizedBox(height:24),
              switch(_section){
                0=>_dashboard(),
                1=>_calendar(),
                2=>_quoteLab(),
                3=>_engines(),
                4=>_info('Archivio personale','Nessun dato registrato. La sincronizzazione con iPhone richiede un account protetto e un archivio separato.',Icons.history),
                _=>_info('Accesso e privacy','Questa anteprima è isolata. Prima di ospitarla con dati reali saranno necessari autenticazione, autorizzazioni e controllo delle richieste API.',Icons.lock_outline),
              },
            ]),
          )),
        )),
      ]),
    );
  }
  Widget _dashboard()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    _tiles([
      _tile('Calendario','N/D','Feed non collegato',Icons.calendar_month_outlined,onTap:()=>_select(1)),
      _tile('Motori AI','4 moduli','Accesso previsto',Icons.psychology_outlined,onTap:()=>_select(3)),
      _tile('Quote Lab','N/D','Studio indipendente',Icons.insights,onTap:()=>_select(2)),
    ]),
    const SizedBox(height:24),
    const Text('Moduli di analisi',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    _engines(),
    const SizedBox(height:24),
    _info('Monitoraggio statistico','Confronto tra probabilità implicite e dati storici. Le metriche saranno disponibili dopo osservazioni verificate.',Icons.bar_chart),
  ]);
  Widget _calendar()=>_info('Calendario partite','Nessuna partita caricata. Il calendario sarà collegato al feed soltanto dopo la verifica delle licenze e della sicurezza.',Icons.calendar_today);
  Widget _engines()=>_tiles([
    _tile('SmartBet AI','1° motore','Modulo previsto',Icons.psychology_outlined),
    _tile('Diego AI','2° motore','Modulo previsto',Icons.psychology_outlined),
    _tile('Simulatore AI','3° motore','Modulo previsto',Icons.memory),
    _tile('Meta AI','4° motore','Modulo previsto',Icons.hub_outlined),
  ]);
  Widget _quoteLab()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    _tiles([
      _tile('Osservazioni','—','Nessuna registrazione',Icons.list_alt),
      _tile('Risultati verificati','—','Nessun risultato',Icons.check_circle_outline),
      _tile('Errore Brier','N/D','Evidenza insufficiente',Icons.insights),
    ]),
    const SizedBox(height:16),
    _info('Confronto indipendente 1X2','Il laboratorio confronterà le terne dello stesso bookmaker con uno storico qualificato. Le frequenze storiche non sono probabilità validate.',Icons.science_outlined),
  ]);
  Widget _tiles(List<Widget> children)=>LayoutBuilder(builder:(context,c){
    final columns=c.maxWidth>=800?3:c.maxWidth>=500?2:1;
    final width=(c.maxWidth-12*(columns-1))/columns;
    return Wrap(spacing:12,runSpacing:12,children:[
      for(final child in children)SizedBox(width:width,child:child),
    ]);
  });
  Widget _tile(String title,String value,String caption,IconData icon,{VoidCallback? onTap})=>
    Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:onTap,child:Padding(
      padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,
        children:[Icon(icon,color:_emerald),const SizedBox(height:14),
          Text(title,style:const TextStyle(color:Colors.white70)),
          const SizedBox(height:4),Text(value,style:const TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
          const SizedBox(height:8),Text(caption,style:const TextStyle(color:Colors.white70)),
        ]))));
  Widget _info(String title,String description,IconData icon)=>Card(child:Padding(
    padding:const EdgeInsets.all(20),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Icon(icon,color:_emerald,size:30),const SizedBox(width:16),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),Text(description),
      ])),
    ])));
}
