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
      appBar:AppBar(backgroundColor:_night,
        title:const Text('GoalVdLine Web',overflow:TextOverflow.ellipsis,style:TextStyle(color:_emerald,fontWeight:FontWeight.bold)),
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
          key:ValueKey('${_section}-${_module??''}'),padding:EdgeInsets.all(wide?28:16),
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
    _tiles([
      _tile('Calendario','N/D','Feed non collegato',Icons.calendar_month_outlined,onTap:()=>_select(1)),
      _tile('Motori AI','4 moduli','Accesso previsto',Icons.psychology_outlined,onTap:()=>_select(3)),
      _tile('Quote Lab','N/D','Studio indipendente',Icons.insights,onTap:()=>_select(2)),
    ]),
    const SizedBox(height:12),
    FilledButton.icon(key:const Key('web-all-modules'),onPressed:()=>_select(6),icon:const Icon(Icons.apps_outlined),label:const Text('Tutte le sezioni dell’app')),
    const SizedBox(height:12),
    Wrap(spacing:8,runSpacing:8,children:[
      OutlinedButton.icon(key:const Key('dashboard-analysis'),onPressed:()=>_openModule('Analisi Partite'),icon:const Icon(Icons.analytics_outlined),label:const Text('Analisi Partite')),
      OutlinedButton.icon(key:const Key('dashboard-personal'),onPressed:()=>_openModule('Le mie schedine'),icon:const Icon(Icons.folder_outlined),label:const Text('Le mie schedine')),
    ]),
    const SizedBox(height:24),
    const Text('Moduli di analisi',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    _engines(),
    const SizedBox(height:24),
    _info('Monitoraggio statistico','Confronto tra probabilità implicite e dati storici. Le metriche saranno disponibili dopo osservazioni verificate.',Icons.bar_chart),
  ]);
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
      _tiles([for(final entry in _appModules.entries)
        _tile(entry.key,'Anteprima',entry.value,Icons.folder_open,
          onTap:()=>_openModule(entry.key))]),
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
    _info('Stato del progetto — W28',
      'Anteprima offline, non un sito operativo. Calendario sintetico, nuclei matematici, Quote Lab e archivi demo disponibili per collaudo. Feed reali, motori completi, account, salvataggio permanente, HTTPS e secondo fattore di produzione non integrati. Nessun servizio pubblico attivo.',
      Icons.fact_check_outlined),
    const SizedBox(height:12),
    _info('Prima della messa online',
      'Da verificare: autorizzazione dati, quota condivisa, hosting HTTPS privato, identità e ruoli, archivi protetti e compatibilità sui dispositivi reali. Nessun collegamento attivo.',Icons.shield_outlined),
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
