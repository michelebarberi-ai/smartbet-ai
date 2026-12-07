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
