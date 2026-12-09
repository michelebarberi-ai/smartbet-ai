import 'package:flutter/material.dart';

/// Synthetic synchronization contract exercise, deliberately in memory only.
/// Never reads device storage, real account IDs or mobile histories.
class DemoArchiveRecord {
  final String id,title;
  final int revision;
  final bool deleted;
  const DemoArchiveRecord(this.id,this.title,this.revision,{this.deleted=false});
  bool get valid=>RegExp(r'^demo-[a-z0-9-]{1,60}$').hasMatch(id)&&
    revision>0&&revision<=1000000&&title.trim().isNotEmpty&&title.length<=100;
  bool same(DemoArchiveRecord other)=>id==other.id&&title==other.title&&
    revision==other.revision&&deleted==other.deleted;
}
class DemoArchiveConflict{
  final DemoArchiveRecord local,incoming;
  const DemoArchiveConflict(this.local,this.incoming);
}
class DemoArchiveMerge{
  final List<DemoArchiveRecord> records;
  final List<DemoArchiveConflict> conflicts;
  final int added,updated,unchanged;
  const DemoArchiveMerge(this.records,this.conflicts,this.added,this.updated,this.unchanged);
}
/// A preview of explicit conflict resolution, not a production sync protocol.
/// Existing records never get overwritten by differing imported content,
/// even if an imported revision is numerically higher. Tombstones are retained.
/// Reject malformed batches atomically. No timestamp-based last-write-wins.
DemoArchiveMerge previewMerge(List<DemoArchiveRecord> local,List<DemoArchiveRecord> incoming){
  Map<String,DemoArchiveRecord> checked(List<DemoArchiveRecord> rows){
    if(rows.length>100)throw const FormatException('Archivio demo troppo grande');
    final map=<String,DemoArchiveRecord>{};
    for(final r in rows){
      if(!r.valid||map.containsKey(r.id))throw const FormatException('Record demo non valido o duplicato');
      map[r.id]=r;
    }
    return map;
  }
  final current=checked(local),remote=checked(incoming);
  final conflicts=<DemoArchiveConflict>[];
  var added=0,unchanged=0;
  for(final entry in remote.entries){
    final existing=current[entry.key];
    if(existing==null){current[entry.key]=entry.value;added++;continue;}
    if(existing.same(entry.value)){unchanged++;continue;}
    conflicts.add(DemoArchiveConflict(existing,entry.value));
  }
  if(current.length>100)throw const FormatException('Archivio demo troppo grande');
  return DemoArchiveMerge(List.unmodifiable(current.values),List.unmodifiable(conflicts),added,0,unchanged);
}
const demoLocalArchive=[
  DemoArchiveRecord('demo-note-a','Appunto dimostrativo A',1),
  DemoArchiveRecord('demo-note-b','Appunto dimostrativo B',2),
  DemoArchiveRecord('demo-note-deleted','Appunto rimosso',3,deleted:true),
];
const demoIncomingArchive=[
  DemoArchiveRecord('demo-note-a','Appunto dimostrativo A',1),
  DemoArchiveRecord('demo-note-b','Versione alternativa dimostrativa B',3),
  DemoArchiveRecord('demo-note-c','Appunto dimostrativo C',1),
  DemoArchiveRecord('demo-note-deleted','Appunto rimosso',1),
];
class PreviewArchive extends StatefulWidget{
  const PreviewArchive({super.key});
  @override
  State<PreviewArchive> createState()=>_PreviewArchiveState();
}
class _PreviewArchiveState extends State<PreviewArchive>{
  DemoArchiveMerge? _result;
  @override
  Widget build(BuildContext context){
    final result=_result;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Archivio personale',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const Text('Simulazione con appunti inventati. Nessun accesso a iPhone, database o account.'),
      const SizedBox(height:12),
      const Card(child:ListTile(leading:Icon(Icons.lock_outline),
        title:Text('Sincronizzazione reale disattivata'),
        subtitle:Text('Richiede accesso autenticato, consenso esplicito, isolamento per account e backup.'))),
      const SizedBox(height:12),
      FilledButton.icon(key:const Key('demo-sync-run'),onPressed:()=>setState((){
        _result=previewMerge(demoLocalArchive,demoIncomingArchive);
      }),icon:const Icon(Icons.sync),label:const Text('Simula confronto archivi')),
      if(result!=null)...[
        const SizedBox(height:12),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Nuovi record: ${result.added}'),
            Text('Identici: ${result.unchanged}'),
            Text('Conflitti da esaminare: ${result.conflicts.length}'),
            const Text('Sovrascritture automatiche: 0'),
            const Text('I record rimossi non vengono ripristinati automaticamente.'),
          ]))),
        for(final conflict in result.conflicts)
          Card(child:ListTile(leading:const Icon(Icons.warning_amber),
            title:Text(conflict.local.title),
            subtitle:Text('Versione locale ${conflict.local.revision} · in arrivo ${conflict.incoming.revision}\n'
              'In arrivo: ${conflict.incoming.title}\n'
              'Conflitto non risolto: conserva la versione locale.'))),
        const SizedBox(height:12),
        OutlinedButton(onPressed:()=>setState(()=>_result=null),child:const Text('Azzera simulazione')),
      ],
    ]);
  }
}


/// W08: fictional records only, isolated from the synchronization prototype.
/// No odds, predictions, persistence, real fixture IDs or network access.
class DemoSavedSelection {
  final String id,fixtureId,fixture,country,competition,market;
  const DemoSavedSelection(this.id,this.fixtureId,this.fixture,this.country,this.competition,this.market);
}
const demoSavedSelections=[
  DemoSavedSelection('demo-s1','demo-f1','Aurora – Bosco','Paese demo A','Lega demo A','Mercato A'),
  DemoSavedSelection('demo-s2','demo-f1','Aurora – Bosco','Paese demo A','Lega demo A','Mercato B'),
  DemoSavedSelection('demo-s3','demo-f2','Lago – Collina','Paese demo B','Lega demo B','Mercato A'),
];
class DemoPersonalList {
  final String name;
  final List<DemoSavedSelection> _rows=[];
  DemoPersonalList(this.name);
  List<DemoSavedSelection> get rows=>List.unmodifiable(_rows);
  bool add(DemoSavedSelection selection){
    if(!demoSavedSelections.contains(selection) || _rows.any((r)=>r.id==selection.id))return false;
    _rows.add(selection);
    return true;
  }
  void remove(String id)=>_rows.removeWhere((r)=>r.id==id);
  Map<String,List<DemoSavedSelection>> get groups{
    final groups=<String,List<DemoSavedSelection>>{};
    for(final row in _rows){
      groups.putIfAbsent(row.fixtureId,()=>[]).add(row);
    }
    return groups;
  }
}
class DemoPersonalArchive {
  final List<DemoPersonalList> _lists=[DemoPersonalList('Archivio demo')];
  int selectedIndex=0;
  DemoPersonalArchive(){
    for(final row in demoSavedSelections.take(2)){selected.add(row);}
  }
  List<DemoPersonalList> get lists=>List.unmodifiable(_lists);
  DemoPersonalList get selected=>_lists[selectedIndex];
  bool create(String value){
    final name=value.trim();
    if(name.isEmpty||name.length>60||_lists.length>=20||
      _lists.any((list)=>list.name.toLowerCase()==name.toLowerCase()))return false;
    _lists.add(DemoPersonalList(name));
    selectedIndex=_lists.length-1;
    return true;
  }
}
class PreviewPersonalLists extends StatefulWidget {
  final DemoPersonalArchive archive;
  const PreviewPersonalLists({super.key,required this.archive});
  @override
  State<PreviewPersonalLists> createState()=>_PreviewPersonalListsState();
}
class _PreviewPersonalListsState extends State<PreviewPersonalLists>{
  final _name=TextEditingController();
  DemoSavedSelection _candidate=demoSavedSelections.first;
  String? _notice;
  @override
  void dispose(){_name.dispose();super.dispose();}
  @override
  Widget build(BuildContext context){
    final archive=widget.archive;
    final list=archive.selected;
    final groups=list.groups;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Archivio di prova in memoria. Squadre e mercati inventati; nessuna quota o previsione. I dati si azzerano ricaricando la pagina.'),
      const SizedBox(height:12),
      TextField(key:const Key('demo-list-name'),controller:_name,maxLength:60,
        decoration:const InputDecoration(labelText:'Nome nuova schedina',border:OutlineInputBorder())),
      FilledButton.icon(key:const Key('demo-list-create'),onPressed:()=>setState((){
        if(archive.create(_name.text)){_name.clear();_notice='Archivio creato.';}
        else{_notice='Nome non valido, già utilizzato o limite raggiunto.';}
      }),icon:const Icon(Icons.add),label:const Text('Crea archivio demo')),
      const SizedBox(height:12),
      Wrap(spacing:8,runSpacing:8,children:[
        for(var i=0;i<archive.lists.length;i++)
          ChoiceChip(label:Text(archive.lists[i].name),selected:archive.selectedIndex==i,
            onSelected:(_)=>setState((){archive.selectedIndex=i;_notice=null;})),
      ]),
      const SizedBox(height:12),
      Text('${groups.length} partite · ${list.rows.length} selezioni',
        style:Theme.of(context).textTheme.titleMedium),
      const SizedBox(height:8),
      DropdownButton<DemoSavedSelection>(key:const Key('demo-list-candidate'),isExpanded:true,value:_candidate,
        items:[for(final row in demoSavedSelections)
          DropdownMenuItem(value:row,child:Text('${row.fixture} · ${row.market}',overflow:TextOverflow.ellipsis))],
        onChanged:(row){if(row!=null)setState(()=>_candidate=row);}),
      OutlinedButton.icon(key:const Key('demo-list-add'),onPressed:()=>setState((){
        final sameFixture=list.rows.any((r)=>r.fixtureId==_candidate.fixtureId);
        if(!list.add(_candidate)){_notice='Selezione già presente.';}
        else{_notice=sameFixture?'Selezioni della stessa partita raggruppate.':'Selezione demo aggiunta.';}
      }),icon:const Icon(Icons.add_circle_outline),label:const Text('Aggiungi selezione demo')),
      if(_notice!=null) Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(_notice!)),
      const SizedBox(height:8),
      if(groups.isEmpty)const Text('Nessuna selezione in questo archivio.'),
      for(final entry in groups.entries)
        Card(child:ExpansionTile(key:ValueKey('demo-group-${archive.selectedIndex}-${entry.key}'),
          title:Text(entry.value.first.fixture),
          subtitle:Text('${entry.value.first.country} · ${entry.value.first.competition}\n${entry.value.length} mercati'),
          children:[
            if(entry.value.length>1)const Padding(padding:EdgeInsets.all(12),
              child:Text('Mercati della stessa partita: non considerarli eventi indipendenti.')),
            for(final row in entry.value)
              ListTile(title:Text(row.market),trailing:IconButton(
                key:ValueKey('demo-remove-${row.id}'),tooltip:'Rimuovi selezione',
                icon:const Icon(Icons.remove_circle_outline),
                onPressed:()=>setState((){list.remove(row.id);_notice='Selezione rimossa.';}))),
          ])),
    ]);
  }
}
