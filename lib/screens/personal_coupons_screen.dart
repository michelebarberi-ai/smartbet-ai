import 'package:flutter/material.dart';
import '../services/personal_coupon_store.dart';
import '../services/goalvdline_coupon_risk_service.dart';
import '../widgets/goalvdline_coupon_risk_notice.dart';
import '../services/personal_coupon_review_service.dart';
import '../services/smartbet_analysis_history_store.dart';
import '../widgets/personal_coupon_match_tile.dart';
import '../services/goalvdline_native_forecast_study.dart';
import '../services/goalvdline_intelligent_review_service.dart';

class PersonalCouponsScreen extends StatefulWidget {
  const PersonalCouponsScreen({super.key});
  @override
  State<PersonalCouponsScreen> createState() => _PersonalCouponsScreenState();
}

class _PersonalCouponsScreenState extends State<PersonalCouponsScreen> {
  final store = PersonalCouponStore.instance;
  final history = SmartBetAnalysisHistoryStore.instance;
  final reviewService = const PersonalCouponReviewService();
  bool _refreshing = false;
  Map<int,List<GoalVdLineNativeForecast>> _nativeByFixture={};
  bool _nativeLoading=true;
  String? _nativeError;

  Future<void> _loadNative() async {
    try {
      final data=await GoalVdLineNativeForecastStudy.instance.read();
      final index=<int,List<GoalVdLineNativeForecast>>{};
      for(final f in data){(index[f.fixtureId]??=[]).add(f);}
      if(mounted)setState((){_nativeByFixture=index;_nativeLoading=false;_nativeError=null;});
    } catch (_) {
      if(mounted)setState((){_nativeLoading=false;_nativeError='Archivio individuale non leggibile.';});
    }
  }

  Future<void> _editMarket(PersonalCoupon coupon, PersonalSelection pick) async {
    final controller = TextEditingController(text: pick.currentMarket);
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifica il mercato scelto'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Proposta iniziale: ${pick.market}'),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLength: 90,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Mercato della tua scelta',
                hintText: 'Es. UNDER 3.5, 1X, GOAL',
              ),
            ),
            const Text(
              'La previsione iniziale resta salvata. '
              'La quota e la probabilità originarie '
              'non valgono per un mercato modificato.',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Salva scelta'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (chosen == null || chosen.isEmpty) return;
    final changed = await store.changeSelectionMarket(
      coupon.id, pick.fixtureId, pick.market, chosen,
    );
    if (!mounted) return;
    if (!changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(
          'Scelta non salvata: controlla il mercato o i duplicati.',
        )),
      );
    }
  }

  Future<void> _refreshResults() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await store.initialize();
      await history.initialize();
      final report = await reviewService.fetchFinished(
        selections: store.coupons.expand((coupon) => coupon.selections),
        history: history.records,
      );
      final updated = await store.registerVerifiedResults(report.scores);
      await _loadNative();
      if (!mounted) return;
      final message = [
        'Risultati aggiornati: $updated selezioni.',
        if (report.fixturesNotFinal > 0)
          '${report.fixturesNotFinal} partite ancora non verificate.',
        if (report.missingKickoff > 0)
          'Alcuni vecchi pronostici non hanno la data per la ricerca.',
        if (report.apiErrors > 0)
          'Impossibile recuperare ${report.apiErrors} giornate.',
      ].join(' ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(
          'Aggiornamento non riuscito. Nessun risultato è stato inventato.',
        )),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  /// Previous versions saved no country or league; recover those fields
  /// from the already persisted prediction archive without any network call.
  SmartBetAnalysisRecord? _archivedMatch(PersonalSelection selection) {
    for (final record in history.records) {
      if (record.fixtureId.toString() == selection.fixtureId &&
          (record.country.trim().isNotEmpty ||
           record.league.trim().isNotEmpty)) {
        return record;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    store.initialize();
    history.initialize();
    _loadNative();
  }

  Future<String?> _askName({String? initial}) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(initial == null ? 'Nuova schedina' : 'Rinomina schedina'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(hintText: 'Nome della schedina'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context),
              child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Salva')),
        ],
      ),
    );
    controller.dispose();
    return result?.isNotEmpty == true ? result : null;
  }

  /// Multiplication is informative only for different fixtures with real odds.
  /// A second market on the same match must never inflate a total.
  double? _combinedOdds(PersonalCoupon coupon) {
    if(coupon.unresolvedChoices||coupon.activeSelections.isEmpty)return null;
    var result=1.0;
    for(final pick in coupon.activeSelections){
      final odd = pick.currentOdds;
      if (odd == null || !odd.isFinite || odd <= 1.20) return null;
      result *= odd;
    }
    return result.isFinite ? result : null;
  }

  Widget _marketReviewPanel(List<SmartBetAnalysisRecord> records) {
    final segments = reviewService.marketErrors(store.coupons, records);
    return Card(
      child: ExpansionTile(
        key: const Key('b78-personal-market-review'),
        leading: const Icon(Icons.bar_chart, color: Color(0xFF95D5B2)),
        title: const Text('Mercati da rivedere'),
        subtitle: const Text(
          'Errori verificati per campionato e mercato, '
          'senza contare più volte i pronostici ripetuti.',
          style: TextStyle(fontSize: 11),
        ),
        children: [
          if (segments.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Non ci sono ancora esiti sufficienti per mostrare '
                'errori verificati sulle schedine personali.',
              ),
            ),
          for (final segment in segments.take(6))
            ListTile(
              dense: true,
              title: Text(
                '${segment.league} · ${segment.market}',
                style: const TextStyle(fontSize: 12),
              ),
              subtitle: Text(
                '${segment.country} · '
                '${segment.editedByUser ? "Scelta personale" : "Mercato salvato dall’app"}'
                ' · ${segment.sampleSize} esiti distinti',
                style: const TextStyle(fontSize: 10),
              ),
              trailing: Text(
                '${segment.wrong} errati',
                style: const TextStyle(
                  color: Colors.orangeAccent, fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Text(
              'Campioni descrittivi, non classifiche affidabili né '
              'misure dell’accuratezza dei singoli motori AI. '
              'Le scelte personali sono tenute separate. '
              'Per l’affidabilità per motore usa Qualità e apprendimento.',
              style: TextStyle(color: Colors.white54, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _intelligentReview(PersonalSelection pick,List<SmartBetAnalysisRecord> records) {
    final r=const GoalVdLineIntelligentReviewService().review(pick:pick,
      forecasts:_nativeByFixture[int.tryParse(pick.fixtureId)]??const [],
      history:records,asOf:DateTime.now().toUtc());
    String label(PersonalPickReviewStatus s)=>switch(s){
      PersonalPickReviewStatus.correct=>'Corretta',PersonalPickReviewStatus.wrong=>'Errata',
      PersonalPickReviewStatus.pending=>'In attesa',PersonalPickReviewStatus.unsupported=>'Non verificabile',
      PersonalPickReviewStatus.disputed=>'Dati discordanti',};
    String pct(double p)=>(p*100).toStringAsFixed(1)+'%';
    Widget row(GoalVdLineReviewedForecast f)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),
      child:Text('${f.engine.name} · ${f.market} · ${pct(f.probability)} · '
        '${f.hit==null?'Esito N/D':f.hit!?'Corretto':'Errato'}',style:const TextStyle(fontSize:11)));
    return ExpansionTile(key:const Key('b85-intelligent-review'),tilePadding:EdgeInsets.zero,
      title:const Text('Revisione intelligente',style:TextStyle(fontSize:13)),
      childrenPadding:const EdgeInsets.all(8),children:[
        Text('Mercato originale: ${pick.market} · ${label(r.originalStatus)}'),
        if(r.manual)Text('Scelta modificata: ${pick.currentMarket} · ${label(r.selectedStatus)}'),
        if(r.savedProbability!=null)Text('Stima salvata: ${pct(r.savedProbability!)}'),
        if(r.savedSquaredError!=null)Text('Errore quadratico osservato: ${r.savedSquaredError!.toStringAsFixed(4)}'),
        if(r.conflictingScore)const Text('Esiti discordanti: confronto sospeso.',style:TextStyle(color:Colors.orangeAccent)),
        if(!r.preMatchSaved)const Text('Salvataggio pre-match non documentato: nessuna attribuzione ai motori.'),
        if(_nativeLoading)const Text('Caricamento archivio…'),
        if(_nativeError!=null)Text(_nativeError!),
        if(r.sameMarket.isEmpty)const Text('Stime originali dei motori sul mercato: N/D')
        else ...[const Text('Stime native disponibili prima del salvataggio'),for(final f in r.sameMarket)row(f)],
        if(r.otherMarkets.isNotEmpty)ExpansionTile(title:const Text('Altri mercati già analizzati'),
          children:[for(final f in r.otherMarkets)row(f)]),
        const Text('Confronto descrittivo, non prova di sovrastima sistematica. '
          'Le stime native possono differire dalla selezione ufficiale; nessuna alternativa viene ricostruita a posteriori.',
          style:TextStyle(fontSize:10,color:Colors.white54)),
      ]);
  }

  Widget _groupedPick(PersonalCoupon coupon,PersonalSelection pick,List<SmartBetAnalysisRecord> records,
      Map<String,int> repeated,{bool showMatchHeader=true})=>PersonalCouponMatchTile(
    key:ValueKey('personal-selection-${coupon.id}-${pick.fixtureId}-${pick.market}'),
    selection:pick,showMatchHeader:showMatchHeader,archivedMatch:_archivedMatch(pick),
    review:reviewService.review(pick,records),intelligentReview:_intelligentReview(pick,records),
    repeatedAcrossCoupons:reviewService.repeatedInCoupons(pick,repeated),
    onEditMarket:()=>_editMarket(coupon,pick),
    onRemove:()=>store.removeSelection(coupon.id,pick.fixtureId,pick.market),
  );

  Widget _fixtureGroup(PersonalCoupon coupon,String id,List<PersonalSelection> picks,
      List<SmartBetAnalysisRecord> records,Map<String,int> repeated){
    final research=coupon.research.where((r)=>r.fixtureId==id).toList();

    final first=picks.isEmpty?null:picks.first,archived=first==null?null:_archivedMatch(first);
    final study=research.isEmpty?null:research.first;
    final chosen=coupon.chosenFor(id);
    final native=(_nativeByFixture[int.tryParse(id)]??const <GoalVdLineNativeForecast>[]).where((f)=>
      f.valid&&!f.recordedAt.isAfter(DateTime.now())&&
      (picks.any((p)=>p.kickoffAt?.toUtc()==f.kickoff&&p.country==f.country&&p.league==f.league)||
       research.any((r)=>r.kickoffAt.toUtc()==f.kickoff&&r.country==f.country&&r.league==f.league))).toList();
    final markets=<String>{for(final p in picks)personalMarketKey(p.market),
      for(final r in research)personalMarketKey(r.market),for(final f in native)personalMarketKey(f.market)};

    final metadata=[first?.country??archived?.country??study?.country??'',first?.league??archived?.league??study?.league??'']
      .where((x)=>x.trim().isNotEmpty).join(' · ');
    return Card(child:ExpansionTile(
      key:ValueKey('personal-fixture-group-${coupon.id}-$id'),
      title:Text(first?.match??study!.match),
      subtitle:Text('${metadata.isEmpty?'Paese e campionato non disponibili':metadata}\n'
        '${picks.length} mercati salvati · ${research.length} osservazioni di ricerca'),
      children:[
        const Padding(padding:EdgeInsets.all(10),child:Text(
          'Mercati della stessa partita: non sono eventi indipendenti e le quote non vengono moltiplicate.',
          style:TextStyle(color:Colors.orangeAccent,fontSize:11))),
        if(picks.length>1)...[
          const Padding(padding:EdgeInsets.all(8),child:Text('Scelta personale · le alternative restano archiviate')),
          for(final pick in picks)ListTile(
            leading:Icon(chosen?.market==pick.market?Icons.radio_button_checked:Icons.radio_button_unchecked),
            title:Text(pick.currentMarket),subtitle:Text(chosen?.market==pick.market?'Scelta attiva':'Alternativa'),
            onTap:()=>store.chooseProposal(coupon.id,id,pick.market)),
          if(chosen!=null)TextButton(onPressed:()=>store.clearProposal(coupon.id,id),
            child:const Text('Azzera scelta')),
        ],
        if(markets.isNotEmpty)ExpansionTile(title:const Text('Confronto per mercato · motori e Quote Lab'),
          children:[
            for(final market in markets)ExpansionTile(title:Text(market),children:[
              for(final engine in SmartBetAnalysisEngine.values)ListTile(dense:true,
                title:Text(switch(engine){SmartBetAnalysisEngine.smartBet=>'SmartBet AI',SmartBetAnalysisEngine.diego=>'Diego AI',
                  SmartBetAnalysisEngine.simulator=>'Simulatore AI',SmartBetAnalysisEngine.metaAi=>'Meta AI'}),
                subtitle:Text(native.where((f)=>f.engine==engine&&personalMarketKey(f.market)==market)
                  .map((f)=>'${(f.probability*100).toStringAsFixed(1)}% · stima nativa pre-match').join(' / ').isEmpty?'N/D':
                  native.where((f)=>f.engine==engine&&personalMarketKey(f.market)==market)
                  .map((f)=>'${(f.probability*100).toStringAsFixed(1)}% · stima nativa pre-match').join(' / '))),
              for(final method in ['Historical','Intermarket','IntermarketMargin'])ListTile(dense:true,title:Text(switch(method){'Historical'=>'Quote Lab · Storico','Intermarket'=>'Quote Lab · Vincoli esatti',_=>'Quote Lab · Ipotesi sul margine'}),
                subtitle:Text(research.where((r)=>r.method==method&&personalMarketKey(r.market)==market)
                  .map((r)=>r.historical?'${(100*r.lower).toStringAsFixed(1)}% · ${r.samples} partite':
                    '${(100*r.lower).toStringAsFixed(1)}–${(100*r.upper).toStringAsFixed(1)}% · ${r.bookmaker}').join(' / ').isEmpty?'N/D':
                  research.where((r)=>r.method==method&&personalMarketKey(r.market)==market)
                  .map((r)=>r.historical?'${(100*r.lower).toStringAsFixed(1)}% · ${r.samples} partite':
                    '${(100*r.lower).toStringAsFixed(1)}–${(100*r.upper).toStringAsFixed(1)}% · ${r.bookmaker}').join(' / '))),
              const Text('Confronto descrittivo: nessuna media tra metodi, nessuna scelta automatica.'),
            ]),
          ]),
        for(final pick in picks)_groupedPick(coupon,pick,records,repeated,showMatchHeader:false),
        if(research.isNotEmpty)const Padding(padding:EdgeInsets.all(10),child:Text(
          'Quote Lab · osservazioni non incluse nelle selezioni o nel totale',style:TextStyle(fontWeight:FontWeight.bold))),
        for(final r in research)ListTile(
          title:Text('${r.market} · ${r.method}'),
          subtitle:Text([
            if(r.historical)'Frequenza Pinnacle/TipsAudit: ${(100*r.lower).toStringAsFixed(1)}% · ${r.samples} partite / ${r.days} giorni'
            else '${r.method=='IntermarketMargin'?'Intervallo con ipotesi sul margine':'Intervallo condizionato'}: ${(100*r.lower).toStringAsFixed(1)}–${(100*r.upper).toStringAsFixed(1)}%',
            'Feed: ${r.bookmaker} · ${r.quotedAt.toLocal()}',
          ].join('\n')),
          trailing:IconButton(tooltip:'Rimuovi osservazione',icon:const Icon(Icons.close),
            onPressed:()=>store.removeResearch(coupon.id,r.key))),

      ],
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Le mie schedine'),
      actions: [
        IconButton(
          tooltip: 'Aggiorna gli esiti delle partite concluse',
          onPressed: _refreshing ? null : _refreshResults,
          icon: _refreshing
              ? const SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () async {
        final name = await _askName();
        if (name != null) await store.create(name);
      },
      icon: const Icon(Icons.add),
      label: const Text('Nuova schedina'),
    ),
    body: AnimatedBuilder(
      animation: Listenable.merge([store, history]),
      builder: (context, _) {
        final records = history.records;
        final repeated = reviewService.repeatedSelections(store.coupons);
        if (store.coupons.isEmpty) {
          return const Center(child: Padding(
            padding: EdgeInsets.all(28),
            child: Text('Crea la tua prima schedina personale. Qui potrai raccogliere pronostici da tutte le sezioni dell’app.',
              textAlign: TextAlign.center),
          ));
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: store.coupons.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) return _marketReviewPanel(records);
            final coupon = store.coupons[index - 1];
            final total = _combinedOdds(coupon);
            final active=coupon.activeSelections;
            final summary = reviewService.summarize(coupon.copyWith(selections:active), records);
            final risk = const GoalVdLineCouponRiskService().evaluate(
              active.map((pick) => GoalVdLineCouponRiskSelection(
                fixtureId: pick.fixtureId,
                probabilityPercent: pick.currentProbability,
                realOdd: pick.currentOdds,
              )),
            );
            return Card(child: ExpansionTile(
              leading: const Icon(Icons.confirmation_number_outlined),
              title: Text(coupon.name),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${coupon.allFixtureIds.length} partite · ${coupon.selections.length} mercati · ${coupon.research.length} studi'
                    '${total == null ? '' : ' · Quota indicativa scelte attive ${total.toStringAsFixed(2)}'}',
                  ),
                  if (coupon.selections.isNotEmpty)
                    Text(
                      'Esiti: ${summary.correct} corretti · '
                      '${summary.wrong} errati · '
                      '${summary.pending} in attesa'
                      '${summary.unsupported == 0 ? '' : ' · ${summary.unsupported} da verificare'}'
                      '${summary.disputed == 0 ? '' : ' · ${summary.disputed} discordanti'}',
                      style: const TextStyle(fontSize: 11),
                    ),
                ],
              ),
              children: [
                if(coupon.unresolvedChoices)const Padding(padding:EdgeInsets.all(10),child:Text('Scegli un mercato per ogni partita con alternative. Totale non disponibile.',style:TextStyle(color:Colors.orangeAccent))),
                if (!coupon.unresolvedChoices&&active.length >= 2)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 9,
                    ),
                    child: GoalVdLineCouponRiskNotice(
                      report: risk, compact: true,
                    ),
                  ),
                for(final id in coupon.allFixtureIds)
                  _fixtureGroup(coupon,id,coupon.byFixture[id]??const [],records,repeated),
                if (coupon.selections.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text(
                      'Revisione basata su risultati finali verificati, '
                      'non sulle probabilità dichiarate. Premi Aggiorna per '
                      'controllare gli esiti disponibili (massimo 5 giornate). '
                      'Mercati non riconosciuti restano da verificare sul bookmaker. '
                      'Se cambi mercato, la quota iniziale non viene riutilizzata.',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton.icon(
                    onPressed: () async {
                      final name = await _askName(initial: coupon.name);
                      if (name != null) await store.rename(coupon.id, name);
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Rinomina'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Eliminare la schedina?'),
                          content: Text('Eliminare "${coupon.name}" e tutte le sue selezioni?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Annulla')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Elimina')),
                          ],
                        ),
                      );
                      if (yes == true) await store.delete(coupon.id);
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Elimina'),
                  ),
                ]),
              ],
            ));
          },
        );
      },
    ),
  );
}
