import 'package:flutter/material.dart';
import 'preview_research.dart';
import 'preview_engines.dart';
import 'preview_archive.dart';

const _night=Color(0xFF0B1929);
const _panel=Color(0xFF152C40);
const _emerald=Color(0xFF34D399);
const _titles=['Dashboard','Calendario','Quote Lab','Motori AI','Storico','Impostazioni','Sezioni app'];
const _icons=[Icons.dashboard_outlined,Icons.calendar_month_outlined,Icons.insights,
  Icons.psychology_outlined,Icons.history,Icons.settings_outlined,Icons.apps_outlined];

class GoalVdLineWebPreview extends StatelessWidget{
  const GoalVdLineWebPreview({super.key});
  @override
  Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,
    title:'GoalVdLine Web — anteprima',
    theme:ThemeData(useMaterial3:true,brightness:Brightness.dark,
      scaffoldBackgroundColor:_night,
      colorScheme:ColorScheme.fromSeed(seedColor:_emerald,brightness:Brightness.dark).copyWith(
        primary:_emerald,surface:_night,surfaceContainerLow:_panel,surfaceContainer:_panel),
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
  String? _module;
  bool _intermarket=false;
  final _personalArchive=DemoPersonalArchive();
  PreviewFixture? _selectedFixture;
  int _calendarTarget=2;
  String _calendarModule='Analisi Partite';
  String? _fixtureNotice;
  void _select(int index)=>setState((){_section=index;_module=null;_fixtureNotice=null;if(index==2)_intermarket=false;if(index==1)_calendarTarget=2;});
  void _openLab(bool intermarket)=>setState((){_section=2;_module=null;_intermarket=intermarket;});
  void _openModule(String name)=>setState((){_section=6;_module=name;_fixtureNotice=null;});
  void _chooseFixtureForAnalysis()=>_chooseFixtureForModule('Analisi Partite');
  void _chooseFixtureForModule(String name)=>setState((){
    _section=1;_calendarTarget=6;_calendarModule=name;_module=null;_fixtureNotice=null;
  });
  void _openSelectedDetail()=>setState((){_section=6;_module='Analisi Partite';_fixtureNotice=null;});
  void _saveFixtureReminder(PreviewFixture fixture)=>setState((){
    final marker=demoFixtureMarkers.firstWhere((r)=>r.fixtureId==fixture.id);
    _fixtureNotice=_personalArchive.selected.add(marker)?'Promemoria demo salvato.':'Promemoria demo già presente.';
  });
  Widget _reminderDestination()=>DropdownButton<int>(
    key:const Key('reminder-destination'),isExpanded:true,value:_personalArchive.selectedIndex,
    items:[for(var i=0;i<_personalArchive.lists.length;i++)
      DropdownMenuItem(value:i,child:Text(_personalArchive.lists[i].name,overflow:TextOverflow.ellipsis))],
    onChanged:(i){if(i!=null)setState((){_personalArchive.selectedIndex=i;_fixtureNotice=null;});});
  @override
  Widget build(BuildContext context){
    final viewport=MediaQuery.sizeOf(context);
    // Avoid a non-scrollable desktop rail on short landscape windows.
    final wide=viewport.width>=900&&viewport.height>=680;
    return Scaffold(
      appBar:AppBar(backgroundColor:_night,centerTitle:false,titleSpacing:wide?18:0,
        title:Text('GoalVdLine Web',maxLines:1,
          style:TextStyle(color:_emerald,fontSize:wide?22:18,fontWeight:FontWeight.w800)),
        actions:const [Padding(padding:EdgeInsets.only(right:12),child:Tooltip(
          message:'Anteprima dimostrativa, dati reali non collegati',
          child:Chip(visualDensity:VisualDensity.compact,label:Text('Demo'))))]),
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
          key:ValueKey('${_section}-${_module??''}'),padding:EdgeInsets.all(wide?28:16),
          child:Align(alignment:Alignment.topCenter,child:ConstrainedBox(
            constraints:const BoxConstraints(maxWidth:1120),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(_titles[_section],style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700)),
              const SizedBox(height:8),
              Container(
                width:double.infinity,
                padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),
                decoration:BoxDecoration(color:const Color(0xFF102338),borderRadius:BorderRadius.circular(10),
                  border:Border.all(color:const Color(0xFF2C4154))),
                child:const Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Icon(Icons.info_outline,color:Color(0xFFEABF78),size:16),
                  SizedBox(width:8),
                  Expanded(child:Text('Prototipo senza collegamento ai dati reali. Nessun pronostico, account o sincronizzazione attivi.',
                    style:TextStyle(color:Colors.white70,fontSize:12,height:1.35))),
                ])),
              const SizedBox(height:14),
              switch(_section){
                0=>_dashboard(),
                1=>_calendar(),
                2=>_quoteLab(),
                3=>PreviewEngineComparison(initial:_selectedFixture),
                4=>const PreviewArchive(),
                5=>_settings(),
                6=>_modules(),
                _=>const SizedBox.shrink(),
              },
            ]),
          )),
        )),
      ]),
    );
  }
  Widget _dashboard()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Analisi e strumenti',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
    const SizedBox(height:10),
    _quickGrid([
      _quick('Crea Schedina',Icons.receipt_long_outlined,()=>_openModule('Crea Schedina'),featured:true,key:const Key('dashboard-create')),
      _quick('Combinazioni AI',Icons.auto_awesome_outlined,()=>_openModule('Combinazioni AI'),key:const Key('dashboard-combinations')),
      _quick('Analisi Partite',Icons.analytics_outlined,()=>_openModule('Analisi Partite'),key:const Key('dashboard-analysis')),
      _quick('X Premium',Icons.stars_outlined,()=>_openModule('X Premium'),key:const Key('dashboard-x')),
      _quick('Analisi Live AI',Icons.monitor_heart_outlined,()=>_openModule('Analisi Live AI'),key:const Key('dashboard-live')),
      _quick('Risultati del Giorno',Icons.scoreboard_outlined,()=>_openModule('Risultati del Giorno'),key:const Key('dashboard-results')),
      _quick('Possibili Marcatori',Icons.sports_soccer,()=>_openModule('Possibili Marcatori'),key:const Key('dashboard-scorers')),
      _quick('Le mie schedine',Icons.folder_outlined,()=>_openModule('Le mie schedine'),key:const Key('dashboard-personal')),
    ]),
    const SizedBox(height:10),
    Align(alignment:Alignment.centerLeft,child:TextButton.icon(
      key:const Key('web-all-modules'),onPressed:()=>_select(6),
      icon:const Icon(Icons.apps_outlined,size:18),label:const Text('Tutte le sezioni dell’app'))),
    const SizedBox(height:10),
    const Text('Dati e ricerca',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
    const SizedBox(height:8),
    _quickGrid([
      _quick('Calendario demo',Icons.calendar_month_outlined,()=>_select(1)),
      _quick('Historical',Icons.history,()=>_openLab(false)),
      _quick('Intermarket',Icons.insights,()=>_openLab(true)),
      _quick('Motori AI · demo',Icons.psychology_outlined,()=>_select(3)),
    ]),
    const SizedBox(height:18),
    const Text('Moduli di analisi',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
    const SizedBox(height:8),
    _quickGrid([
      _quick('SmartBet AI',Icons.psychology_outlined,()=>_select(3)),
      _quick('Diego AI',Icons.psychology_outlined,()=>_select(3)),
      _quick('Simulatore AI',Icons.memory,()=>_select(3)),
      _quick('Meta AI',Icons.hub_outlined,()=>_select(3)),
    ]),
    const SizedBox(height:12),
    _info('Monitoraggio statistico','Confronto tra probabilità implicite e dati storici. Le metriche saranno disponibili dopo osservazioni verificate.',Icons.bar_chart),
  ]);
  Widget _quickGrid(List<Widget> children)=>LayoutBuilder(builder:(context,c){
    final columns=c.maxWidth>=680?4:c.maxWidth>=270?2:1;
    final width=(c.maxWidth-8*(columns-1))/columns;
    return Wrap(spacing:8,runSpacing:8,children:[
      for(final child in children)SizedBox(width:width,child:child),
    ]);
  });
  Widget _quick(String title,IconData icon,VoidCallback onTap,{Key? key,bool featured=false})=>
    OutlinedButton(
      key:key,onPressed:onTap,
      style:OutlinedButton.styleFrom(
        minimumSize:const Size(0,82),padding:const EdgeInsets.symmetric(horizontal:6,vertical:9),
        backgroundColor:featured?const Color(0xFF12483B):_panel,
        foregroundColor:Colors.white,
        side:BorderSide(color:featured?_emerald:const Color(0xFF294357)),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        Icon(icon,color:_emerald,size:23),
        const SizedBox(height:5),
        Text(title,textAlign:TextAlign.center,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600,height:1.2)),
      ]),
    );
  // W11: connected demo routes, with explicit gates for unavailable services.
  static const _appModules=<String,String>{
    'Crea Schedina':'Modulo non collegato.',
    'Combinazioni AI':'Modulo non collegato.',
    'X Premium':'Modulo non collegato.',
    'Analisi Partite':'Scheda dimostrativa collegata a calendario, motori e laboratori; nessuna analisi reale.',
    'Analisi Live AI':'Modulo non collegato.',
    'Risultati del Giorno':'Modulo non collegato.',
    'Possibili Marcatori':'Modulo non collegato.',
    'Le mie schedine':'Archivio dimostrativo in memoria; nessun archivio reale collegato.',
    'Quote Lab Historical':'Studio storico con dati inventati disponibile nell’anteprima.',
    'Quote Lab Intermarket':'Confronto di frequenze congiunte inventate; dati reali non collegati.',
  };
  Widget _modules(){
    final selected=_module;
    if(selected!=null){
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        OutlinedButton.icon(onPressed:()=>setState(()=>_module=null),
          icon:const Icon(Icons.arrow_back),label:const Text('Torna alle sezioni')),
        const SizedBox(height:12),
        _info(selected,_appModules[selected]!,Icons.info_outline),
        if(selected=='Le mie schedine') PreviewPersonalLists(archive:_personalArchive),
        if(selected=='Analisi Partite') _matchDetail(),
        if(_blockedModules.containsKey(selected)) _blockedDetail(selected),
        if(selected=='Quote Lab Historical')
          FilledButton(onPressed:()=>_openLab(false),child:const Text('Apri studio dimostrativo')),
        if(selected=='Quote Lab Intermarket')
          FilledButton(onPressed:()=>_openLab(true),child:const Text('Apri confronto Intermarket')),
      ]);
    }
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Mappa delle funzioni',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      const Text('Le sezioni non collegate sono soltanto anteprime di navigazione.'),
      const SizedBox(height:12),
      _quickGrid([for(final entry in _appModules.entries)
        _quick(entry.key,Icons.folder_open,()=>_openModule(entry.key))]),
    ]);
  }
  static const _blockedModules=<String,String>{
    'Crea Schedina':'Generazione non disponibile: mancano dati e motori reali.',
    'Combinazioni AI':'Combinazioni non disponibili: catalogo e dati reali non collegati.',
    'X Premium':'Nessuna selezione disponibile senza dati verificati.',
    'Analisi Live AI':'Feed in tempo reale non collegato.',
    'Risultati del Giorno':'Risultati ufficiali non collegati.',
    'Possibili Marcatori':'Formazioni e dati giocatori non collegati.',
  };
  Widget _blockedDetail(String name)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const SizedBox(height:12),
    _info('Servizio non attivo',_blockedModules[name]!,Icons.lock_outline),
    const SizedBox(height:8),
    OutlinedButton.icon(key:const Key('module-calendar-demo'),onPressed:()=>_chooseFixtureForModule(name),
      icon:const Icon(Icons.calendar_month_outlined),label:const Text('Esplora calendario demo')),
    if(_selectedFixture!=null)...[
      Text('Partita demo selezionata: ${_selectedFixture!.label}',key:const Key('module-selected-fixture')),
      OutlinedButton(key:const Key('module-fixture-detail'),onPressed:_openSelectedDetail,
        child:const Text('Apri scheda partita demo')),
      const SizedBox(height:8),
      const Text('Aggiungi alla mia schedina — solo promemoria demo'),
      _reminderDestination(),
      OutlinedButton.icon(key:const Key('module-save-marker'),
        onPressed:()=>_saveFixtureReminder(_selectedFixture!),
        icon:const Icon(Icons.bookmark_add_outlined),label:const Text('Aggiungi promemoria demo')),
      if(_fixtureNotice!=null)Text(_fixtureNotice!),
      OutlinedButton(key:const Key('module-open-destination'),
        onPressed:()=>_openModule('Le mie schedine'),child:const Text('Apri schedina di destinazione')),
    ],
    if(name=='Crea Schedina'||name=='Combinazioni AI')...[
      const SizedBox(height:12),
      _info('Archivio personale disponibile in prova',
        'Puoi verificare raggruppamento e gestione delle selezioni inventate, senza generare una schedina reale.',Icons.folder_outlined),
      OutlinedButton(key:const Key('module-personal-demo'),
        onPressed:()=>_openModule('Le mie schedine'),child:const Text('Apri archivio dimostrativo')),
    ],
    if(name=='X Premium'||name=='Risultati del Giorno')...[
      const SizedBox(height:12),
      _info('Verifica matematica disponibile',
        'Il nucleo originale può essere collaudato con dati fissi inventati. Non restituisce esiti di partite reali.',Icons.science_outlined),
      OutlinedButton(key:const Key('module-core-demo'),onPressed:()=>_select(3),
        child:const Text('Apri verifica motori')),
    ],
  ]);
  Widget _matchDetail(){
    final fixture=_selectedFixture??previewFixtures.first;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const SizedBox(height:12),
      Card(child:ListTile(
        title:Text(fixture.label,key:const Key('web-detail-fixture')),
        subtitle:Text('${fixture.competition} · ${fixture.time}\nPartita inventata'),
        trailing:const Icon(Icons.sports_soccer))),
      const SizedBox(height:12),
      Wrap(spacing:8,runSpacing:8,children:[
        OutlinedButton.icon(key:const Key('web-detail-calendar'),onPressed:_chooseFixtureForAnalysis,
          icon:const Icon(Icons.calendar_month_outlined),label:const Text('Cambia partita demo')),
        FilledButton.icon(key:const Key('web-detail-engines'),onPressed:()=>setState((){
          _selectedFixture=fixture;_section=3;_module=null;
        }),icon:const Icon(Icons.psychology_outlined),label:const Text('Confronto motori demo')),
        OutlinedButton(key:const Key('web-detail-historical'),onPressed:()=>setState((){
          _selectedFixture=fixture;_section=2;_module=null;_intermarket=false;
        }),child:const Text('Apri Historical')),
        OutlinedButton(key:const Key('web-detail-intermarket'),onPressed:()=>setState((){
          _selectedFixture=fixture;_section=2;_module=null;_intermarket=true;
        }),child:const Text('Apri Intermarket')),
      ]),
      const SizedBox(height:12),
      const Text('Nessuna previsione, risultato ufficiale o dato live disponibile.'),
      const SizedBox(height:8),
      Text('Archivio attivo: ${_personalArchive.selected.name}'),
      _reminderDestination(),
      OutlinedButton.icon(key:const Key('web-detail-save-marker'),onPressed:()=>_saveFixtureReminder(fixture),icon:const Icon(Icons.bookmark_add_outlined),label:const Text('Aggiungi promemoria demo')),
      if(_fixtureNotice!=null)Text(_fixtureNotice!),
      OutlinedButton(key:const Key('web-detail-personal'),onPressed:()=>_openModule('Le mie schedine'),
        child:const Text('Apri le mie schedine demo')),
    ]);
  }
  Widget _settings()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    _info('Accesso e privacy','Questa anteprima è isolata. Prima di ospitarla con dati reali saranno necessari autenticazione, autorizzazioni e controllo delle richieste API.',Icons.lock_outline),
    const SizedBox(height:12),
    _info('Area amministratore — non attiva',
      'Nessun accesso amministrativo da questa interfaccia. Esiste un prototipo server locale separato per verificare sessioni e autorizzazioni; autenticazione di produzione e secondo fattore non sono ancora attivi.',
      Icons.admin_panel_settings_outlined),
    const SizedBox(height:12),
    _info('Sincronizzazione app e sito','Disattivata. Il confronto degli archivi in Storico usa esclusivamente dati inventati.',Icons.sync_disabled),
    const SizedBox(height:12),
    _info('Stato del progetto',
      'Anteprima dimostrativa, non un sito operativo. Calendario sintetico, nuclei matematici, Quote Lab e archivi demo disponibili per collaudo. Feed reali, orchestrazione completa, account applicativi e salvataggio permanente non integrati.',
      Icons.fact_check_outlined),
    const SizedBox(height:12),
    _info('Prima del collegamento reale',
      'Da verificare: autorizzazione dati, quota condivisa, identità e ruoli applicativi, archivi protetti e compatibilità sui dispositivi reali. Nessun feed reale collegato.',Icons.shield_outlined),
  ]);
  Widget _calendar()=>PreviewCalendar(onOpen:(fixture)=>setState((){
    _selectedFixture=fixture;_intermarket=false;_section=_calendarTarget;
    _module=_calendarTarget==6?_calendarModule:null;_fixtureNotice=null;
  }));
  Widget _engines()=>_tiles([
    _tile('SmartBet AI','1° motore','Modulo previsto',Icons.psychology_outlined,onTap:()=>_select(3)),
    _tile('Diego AI','2° motore','Modulo previsto',Icons.psychology_outlined,onTap:()=>_select(3)),
    _tile('Simulatore AI','3° motore','Modulo previsto',Icons.memory,onTap:()=>_select(3)),
    _tile('Meta AI','4° motore','Modulo previsto',Icons.hub_outlined,onTap:()=>_select(3)),
  ]);
  Widget _quoteLab()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Wrap(spacing:8,runSpacing:8,children:[
      ChoiceChip(key:const Key('lab-historical'),label:const Text('Historical'),
        selected:!_intermarket,onSelected:(_)=>setState(()=>_intermarket=false)),
      ChoiceChip(key:const Key('lab-intermarket'),label:const Text('Intermarket'),
        selected:_intermarket,onSelected:(_)=>setState(()=>_intermarket=true)),
    ]),
    const SizedBox(height:12),
    if(_intermarket)PreviewIntermarket(initial:_selectedFixture,onFixtureChanged:(f)=>setState(()=>_selectedFixture=f))
    else PreviewQuoteStudy(initial:_selectedFixture,onFixtureChanged:(f)=>setState(()=>_selectedFixture=f)),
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
