import 'package:flutter/material.dart';
import '../services/personal_coupon_store.dart';

/// Explicit research-only save. No odds or probabilities enter a coupon leg.
class SavePersonalResearchButton extends StatelessWidget{
  final List<PersonalResearchObservation> observations;
  const SavePersonalResearchButton({super.key,required this.observations});
  Future<void> _save(BuildContext context)async{
    if(observations.isEmpty||observations.any((r)=>!r.canSave(DateTime.now())))return;
    final store=PersonalCouponStore.instance;
    await store.initialize();
    if(!context.mounted)return;
    String? selected;
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>
      StatefulBuilder(builder:(ctx,setState)=>AlertDialog(
        title:const Text('Salva studio nella mia schedina'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Solo confronto di ricerca, non una giocata. Nessuna quota o probabilità entra nel totale. Conferma soltanto se hai diritto di conservare questi dati.'),
          DropdownButton<String>(isExpanded:true,value:selected,hint:const Text('Scegli schedina'),
            items:[for(final c in store.coupons)DropdownMenuItem(value:c.id,child:Text(c.name,overflow:TextOverflow.ellipsis))],
            onChanged:(v)=>setState(()=>selected=v)),
          if(store.coupons.isEmpty)const Text('Crea prima una schedina in Le mie schedine.'),
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Annulla')),
          FilledButton(onPressed:selected==null?null:()=>Navigator.pop(ctx,true),
            child:const Text('Confermo e salvo studio'))],
      )));
    if(confirmed!=true||selected==null||!context.mounted)return;
    try{
      final count=await store.addResearch(selected!,observations,authorized:true);
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(
        count==0?'Studio già presente, scaduto o non compatibile.':'${count} osservazioni aggiunte al confronto.')));
    }catch(_){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Salvataggio non riuscito.')));
    }
  }
  @override
  Widget build(BuildContext context)=>OutlinedButton.icon(
    onPressed:observations.isEmpty||observations.any((r)=>!r.canSave(DateTime.now()))?null:()=>_save(context),
    icon:const Icon(Icons.playlist_add),label:const Text('Salva studio nella mia schedina'));
}
