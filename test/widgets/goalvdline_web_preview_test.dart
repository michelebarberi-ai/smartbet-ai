import 'dart:convert';
import 'package:smartbet_ai_new/web_preview/synthetic_exchange_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/web_preview/goalvdline_web_preview.dart';
import 'package:smartbet_ai_new/web_preview/preview_research.dart';
import 'package:smartbet_ai_new/web_preview/preview_engines.dart';
import 'package:smartbet_ai_new/web_preview/preview_archive.dart';
import 'package:smartbet_ai_new/web_preview/native_core_diagnostic.dart';
import 'package:smartbet_ai_new/web_preview/native_quote_diagnostic.dart';

void main(){
  // W21: traverse the actual shell at three viewport classes, not just
  // isolated widgets. Every unavailable service must stay unavailable.
  for(final size in [const Size(390,844),const Size(768,1024),const Size(1280,900)]){
    testWidgets('W21 complete module catalog at ${size.width}x${size.height}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      Future<void> tapVisible(Finder f)async{
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(),isNull);
      }
      Future<void> navigate(String name)async{
        if(size.width>=900){
          await tapVisible(find.descendant(of:find.byType(NavigationRail),matching:find.text(name)));
        }else{
          await tapVisible(find.byType(DrawerButton));
          await tapVisible(find.descendant(of:find.byType(Drawer),matching:find.text(name)));
        }
      }
      await navigate('Sezioni app');
      for(final name in ['Crea Schedina','Combinazioni AI','X Premium','Analisi Live AI',
        'Risultati del Giorno','Possibili Marcatori','Analisi Partite','Le mie schedine',
        'Quote Lab Historical','Quote Lab Intermarket']){
        await tapVisible(find.text(name));
        if(name=='Analisi Partite'){
          expect(find.byKey(const Key('web-detail-fixture')),findsOneWidget);
        }else if(name=='Le mie schedine'){
          expect(find.byKey(const Key('demo-list-create')),findsOneWidget);
        }else if(name=='Quote Lab Historical'){
          expect(find.text('Apri studio dimostrativo'),findsOneWidget);
        }else if(name=='Quote Lab Intermarket'){
          expect(find.text('Apri confronto Intermarket'),findsOneWidget);
        }else{
          expect(find.text('Servizio non attivo'),findsOneWidget);
        }
        await tapVisible(find.text('Torna alle sezioni'));
      }
      await navigate('Quote Lab');
      expect(find.text('Confronto indipendente 1X2'),findsOneWidget);
      await tapVisible(find.byKey(const Key('lab-intermarket')));
      expect(find.text('Tabella delle frequenze congiunte'),findsOneWidget);
      await navigate('Motori AI');
      expect(find.text('Integrazione reale non attiva'),findsOneWidget);
      await navigate('Storico');
      expect(find.text('Sincronizzazione reale disattivata'),findsOneWidget);
      await navigate('Impostazioni');
      expect(find.text('Area amministratore — non attiva'),findsOneWidget);
      expect(find.text('Stato del progetto'),findsOneWidget);
      await navigate('Calendario');
      await navigate('Dashboard');
      expect(find.byKey(const Key('web-all-modules')),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }

  testWidgets('W18 lab selection carries to the other independent lab',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Quote Lab')));
    await tester.pumpAndSettle();
    final historical=find.byKey(const Key('web-demo-fixture'));
    await tester.ensureVisible(historical);
    await tester.tap(historical);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Città Nord – Valle Sud').last);
    await tester.pumpAndSettle();
    final tab=find.byKey(const Key('lab-intermarket'));
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<String>>(find.byKey(const Key('web-intermarket-fixture'))).value,'demo-c');
    expect(find.text('Dati congiunti mancanti'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('W18 blocked module links to personal archive demo',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.byKey(const Key('web-all-modules')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Crea Schedina'));
    await tester.tap(find.text('Crea Schedina'));
    await tester.pumpAndSettle();
    expect(find.text('Servizio non attivo'),findsOneWidget);
    final archive=find.byKey(const Key('module-personal-demo'));
    await tester.ensureVisible(archive);
    await tester.tap(archive);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('demo-list-create')),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W17 original Historical and Intermarket fixed synthetic diagnostics',(){
    final h=runHistoricalDiagnostic();
    expect(h.sampleSize,120);
    expect(h.days,40);
    expect(h.frequency,isNotNull);
    expect(h.candidate!.fold<double>(0,(a,b)=>a+b),closeTo(1,1e-10));
    final i=runIntermarketDiagnostic();
    expect(i.base.coherent,isTrue);
    expect(i.expanded.unavailable,isNull);
    expect(i.expanded.inputs,8);
    expect(i.base.ranges['0-0']!.lower,closeTo(.2,1e-8));
    expect(i.summary.direct.length,8);
    expect(i.summary.cross.isNotEmpty,isTrue);
  });

  test('W16 native mathematical cores on fixed fictional inputs',(){
    final a=runNativeCoreDiagnostic();
    final b=runNativeCoreDiagnostic();
    final d=a.diegoCore,s=a.simulatorCore;
    expect(d.simulations,1000);
    expect(d.homeWinProbability+d.drawProbability+d.awayWinProbability,closeTo(1,1e-10));
    expect(d.homeWinProbability,b.diegoCore.homeWinProbability);
    expect(s.input.expectedHomeGoals,d.expectedHomeGoals);
    expect(s.input.expectedAwayGoals,d.expectedAwayGoals);
    expect(s.homeWin+s.draw+s.awayWin,closeTo(1,1e-10));
    expect(s.exactScores.length,625);
    expect(s.truncatedTailProbability,lessThan(1e-6));
    expect(s.marketProbabilities.values.every((p)=>p.isFinite&&p>=0&&p<=1+1e-10),isTrue);
  });
  testWidgets('W16 explicit native diagnostic remains separate from demo cards',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:SingleChildScrollView(child:PreviewEngineComparison()))));
    final button=find.byKey(const Key('native-core-check'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Nucleo Diego: 1000 simulazioni demo completate'),findsOneWidget);
    expect(find.text('Nucleo Poisson: 625 celle di punteggio calcolate'),findsOneWidget);
    expect(find.text('Integrazione reale non attiva'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  for(final size in [const Size(768,1024),const Size(1024,600),const Size(320,568)]){
    testWidgets('W14 compact viewport ${size.width}x${size.height}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      expect(find.byType(NavigationRail),findsNothing);
      await tester.tap(find.byType(DrawerButton));
      await tester.pumpAndSettle();
      final settings=find.descendant(of:find.byType(Drawer),matching:find.text('Impostazioni'));
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(find.text('Area amministratore — non attiva'),findsOneWidget);
      expect(find.text('Stato del progetto'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }

  test('W13 scoped consent, stale plan rejection and rollback',(){
    final sandbox=DemoSyncSandbox();
    expect(()=>sandbox.plan(incomingAccount:'demo-account-b',
      incoming:demoIncomingArchive,consent:true),throwsStateError);
    expect(()=>sandbox.plan(incomingAccount:sandbox.account,
      incoming:demoIncomingArchive,consent:false),throwsStateError);
    DemoSyncPlan plan()=>sandbox.plan(incomingAccount:sandbox.account,
      incoming:demoIncomingArchive,consent:true);
    final first=plan(),stale=plan();
    expect(DemoSyncSandbox().apply(first,confirmed:true),isFalse);
    expect(sandbox.apply(first,confirmed:false),isFalse);
    expect(sandbox.records.length,3);
    expect(sandbox.apply(first,confirmed:true),isTrue);
    expect(sandbox.records.length,4);
    expect(sandbox.records.firstWhere((r)=>r.id=='demo-note-deleted').deleted,isTrue);
    expect(sandbox.apply(stale,confirmed:true),isFalse);
    expect(sandbox.apply(first,confirmed:true),isFalse);
    final after=plan();
    expect(sandbox.rollback(confirmed:false),isFalse);
    expect(sandbox.rollback(confirmed:true),isTrue);
    expect(sandbox.records.length,3);
    expect(sandbox.apply(after,confirmed:true),isFalse);
    expect(sandbox.rollback(confirmed:true),isFalse);
    expect(()=>sandbox.plan(incomingAccount:sandbox.account,
      incoming:[demoIncomingArchive.first,demoIncomingArchive.first],consent:true),throwsFormatException);
    expect(sandbox.records.length,3);
  });
  testWidgets('W13 explicit import and undo',(tester)async{
    tester.view.physicalSize=const Size(1280,1000);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:SingleChildScrollView(child:PreviewArchive()))));
    await tester.tap(find.byKey(const Key('demo-sync-run')));
    await tester.pumpAndSettle();
    final apply=find.byKey(const Key('demo-sync-apply'));
    expect(tester.widget<FilledButton>(apply).onPressed,isNull);
    final consent=find.byKey(const Key('demo-sync-consent'));
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text('Record in memoria: 4'),findsOneWidget);
    final undo=find.byKey(const Key('demo-sync-rollback'));
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(find.text('Record in memoria: 3'),findsOneWidget);
    expect(find.text('Archivio demo precedente ripristinato.'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('W11 selected fixture routes to engines and labs',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.byKey(const Key('dashboard-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web-detail-calendar')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Città Nord – Valle Sud'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('web-detail-fixture'))).data,'Città Nord – Valle Sud');
    await tester.tap(find.byKey(const Key('web-detail-engines')));
    await tester.pumpAndSettle();
    expect(find.text('Fonti primarie disponibili: 0/2'),findsOneWidget);
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Dashboard')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web-detail-intermarket')));
    await tester.pumpAndSettle();
    expect(find.text('Dati congiunti mancanti'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('W11 unavailable live service remains gated',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of:find.byType(Drawer),matching:find.text('Sezioni app')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Analisi Live AI'));
    await tester.tap(find.text('Analisi Live AI'));
    await tester.pumpAndSettle();
    expect(find.text('Servizio non attivo'),findsOneWidget);
    expect(find.text('Feed in tempo reale non collegato.'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W10 packet validates identity, provenance and missing primary values',(){
    final packet=previewEnginePacket('demo-a','1');
    expect(packet.valid,isTrue);
    expect(packet.primaryCoverage,2);
    expect(packet.actualIntegrationEnabled,isFalse);
    expect(packet.simulatorSource,PreviewSimulatorSource.smartBet);
    expect(previewEnginePacket('demo-b','1').displayRows[2].value,isNull);
    expect(previewEnginePacket('demo-c','1').primaryCoverage,0);
    final bad=PreviewEnginePacket('demo-a','1',packet.records);
    expect(bad.valid,isFalse);
    expect(bad.displayRows.every((r)=>!r.available),isTrue);
    expect(PreviewEnginePacket('other','1',packet.records,
      simulatorSource:PreviewSimulatorSource.smartBet).valid,isFalse);
    expect(PreviewEnginePacket('demo-a','1',[
      ...packet.records.take(3),const PreviewEngineRecord(PreviewEngineId.smartBet,.5)],
      simulatorSource:PreviewSimulatorSource.smartBet).valid,isFalse);
    expect(PreviewEnginePacket('demo-a','1',[
      const PreviewEngineRecord(PreviewEngineId.smartBet,null),
      ...packet.records.skip(1)],simulatorSource:PreviewSimulatorSource.diego).valid,isFalse);
    expect(PreviewEnginePacket('demo-a','1',[
      const PreviewEngineRecord(PreviewEngineId.smartBet,double.nan),
      ...packet.records.skip(1)],simulatorSource:PreviewSimulatorSource.smartBet).valid,isFalse);
  });
  testWidgets('W10 primary coverage and integration lock on mobile',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:SingleChildScrollView(
      child:PreviewEngineComparison()))));
    expect(find.text('Fonti primarie disponibili: 2/2'),findsOneWidget);
    expect(find.text('Input demo: SmartBet AI'),findsOneWidget);
    expect(find.text('Integrazione reale non attiva'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W09 joint counts are descriptive and gated',(){
    final study=demoJointStudies['demo-a']!;
    expect(study.total,100);
    expect(study.joint,closeTo(.4,1e-12));
    expect(study.independenceReference,closeTo(.36,1e-12));
    expect(study.difference,closeTo(.04,1e-12));
    expect(demoJointStudies['demo-b']!.difference,isNull);
    expect(demoJointStudies['demo-d']!.difference,closeTo(-.05,1e-12));
    expect(const DemoJointStudy(-1,100,100,100,40).joint,isNull);
    expect(const DemoJointStudy(0,0,0,0,40).joint,isNull);
    expect(const PreviewFixture('demo-invalid','A','B','Demo','0',0,
      [2,3,3],[120,-1,0],40).frequency,isNull);
  });
  testWidgets('W09 separate labs and missing data on desktop',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Quote Lab')));
    await tester.pumpAndSettle();
    expect(find.text('Confronto indipendente 1X2'),findsOneWidget);
    await tester.tap(find.byKey(const Key('lab-intermarket')));
    await tester.pumpAndSettle();
    expect(find.text('Frequenza congiunta demo: 40.0%'),findsOneWidget);
    expect(find.text('Riferimento di indipendenza: 36.0%'),findsOneWidget);
    await tester.tap(find.byKey(const Key('web-intermarket-fixture')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Porto Blu – Stella Verde').last);
    await tester.pumpAndSettle();
    expect(find.text('Campione insufficiente: confronto non calcolato.'),findsOneWidget);
    await tester.tap(find.byKey(const Key('web-intermarket-fixture')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Città Nord – Valle Sud').last);
    await tester.pumpAndSettle();
    expect(find.text('Dati congiunti mancanti'),findsOneWidget);
    await tester.tap(find.byKey(const Key('lab-historical')));
    await tester.pumpAndSettle();
    expect(find.text('Confronto indipendente 1X2'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('W09 Intermarket fits mobile',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:SingleChildScrollView(
      child:PreviewIntermarket()))));
    expect(find.text('Tabella delle frequenze congiunte'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W08 grouping, duplicate protection and independent archives',(){
    final archive=DemoPersonalArchive();
    final first=archive.selected;
    expect(first.groups.length,1);
    expect(first.groups.values.single.length,2);
    expect(first.add(demoSavedSelections.first),isFalse);
    expect(first.add(demoSavedSelections.last),isTrue);
    expect(first.groups.length,2);
    expect(archive.create('  Secondo archivio  '),isTrue);
    expect(archive.selected.name,'Secondo archivio');
    expect(archive.selected.rows,isEmpty);
    expect(archive.create('secondo ARCHIVIO'),isFalse);
    expect(archive.create('   '),isFalse);
    expect(archive.selected.add(demoSavedSelections.first),isTrue);
    expect(first.rows.length,3);
    first.remove('demo-s1');
    expect(first.groups['demo-f1']!.length,1);
    expect(archive.selected.rows.length,1);
    first.remove('demo-s2');
    expect(first.groups.containsKey('demo-f1'),isFalse);
  });
  testWidgets('W08 grouped archive is navigable and editable on desktop',(tester)async{
    tester.view.physicalSize=const Size(1280,1000);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.byKey(const Key('web-all-modules')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Le mie schedine'));
    await tester.tap(find.text('Le mie schedine'));
    await tester.pumpAndSettle();
    expect(find.text('1 partite · 2 selezioni'),findsOneWidget);
    await tester.tap(find.byKey(const Key('demo-list-add')));
    await tester.pumpAndSettle();
    expect(find.text('Selezione già presente.'),findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('demo-group-0-demo-f1')));
    await tester.tap(find.byKey(const ValueKey('demo-group-0-demo-f1')));
    await tester.pumpAndSettle();
    final remove=find.byKey(const ValueKey('demo-remove-demo-s1'));
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.text('1 partite · 1 selezioni'),findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('demo-list-name')));
    await tester.enterText(find.byKey(const Key('demo-list-name')),'Prova nuova');
    await tester.tap(find.byKey(const Key('demo-list-create')));
    await tester.pumpAndSettle();
    expect(find.text('Nessuna selezione in questo archivio.'),findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip,'Archivio demo'));
    await tester.pumpAndSettle();
    expect(find.text('1 partite · 1 selezioni'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('W08 grouped archive mobile layout',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final archive=DemoPersonalArchive();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(
      child:PreviewPersonalLists(archive:archive)))));
    await tester.ensureVisible(find.byKey(const ValueKey('demo-group-0-demo-f1')));
    await tester.tap(find.byKey(const ValueKey('demo-group-0-demo-f1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('demo-remove-demo-s2')),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('W07 desktop catalog and locked administration',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.byKey(const Key('web-all-modules')));
    await tester.pumpAndSettle();
    expect(find.text('Mappa delle funzioni'),findsOneWidget);
    for(final title in ['Crea Schedina','Combinazioni AI','X Premium','Analisi Partite',
      'Analisi Live AI','Risultati del Giorno','Possibili Marcatori','Le mie schedine',
      'Quote Lab Historical','Quote Lab Intermarket']){
      expect(find.text(title),findsOneWidget);
    }
    await tester.ensureVisible(find.text('Quote Lab Historical'));
    await tester.tap(find.text('Quote Lab Historical'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apri studio dimostrativo'));
    await tester.pumpAndSettle();
    expect(find.text('Confronto indipendente 1X2'),findsOneWidget);
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Impostazioni')));
    await tester.pumpAndSettle();
    expect(find.text('Area amministratore — non attiva'),findsOneWidget);
    expect(find.byType(TextField),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('W07 mobile catalog remains navigable',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of:find.byType(Drawer),matching:find.text('Sezioni app')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crea Schedina'));
    await tester.pumpAndSettle();
    expect(find.text('Modulo non collegato.'),findsOneWidget);
    await tester.tap(find.text('Torna alle sezioni'));
    await tester.pumpAndSettle();
    expect(find.text('Mappa delle funzioni'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W06 preserves originals, detects conflicts and retains tombstones',(){
    final merged=previewMerge(demoLocalArchive,demoIncomingArchive);
    expect(merged.added,1);
    expect(merged.unchanged,1);
    expect(merged.updated,0);
    expect(merged.conflicts.length,2);
    expect(merged.records.length,4);
    expect(merged.records.firstWhere((r)=>r.id=='demo-note-b').revision,2);
    expect(merged.records.firstWhere((r)=>r.id=='demo-note-deleted').deleted,isTrue);
    final repeated=previewMerge(merged.records,demoIncomingArchive);
    expect(repeated.added,0);
    expect(repeated.conflicts.length,2);
    expect(()=>previewMerge(demoLocalArchive,[demoIncomingArchive.first,demoIncomingArchive.first]),throwsFormatException);
    expect(()=>previewMerge(demoLocalArchive,[const DemoArchiveRecord('real-id','Not allowed',1)]),throwsFormatException);
    expect(demoLocalArchive.length,3);
  });
  testWidgets('W06 archive conflict preview and reset',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Storico')));
    await tester.pumpAndSettle();
    expect(find.text('Sincronizzazione reale disattivata'),findsOneWidget);
    await tester.tap(find.byKey(const Key('demo-sync-run')));
    await tester.pumpAndSettle();
    expect(find.text('Conflitti da esaminare: 2'),findsOneWidget);
    expect(find.text('Sovrascritture automatiche: 0'),findsOneWidget);
    await tester.ensureVisible(find.text('Azzera simulazione'));
    await tester.tap(find.text('Azzera simulazione'));
    await tester.pumpAndSettle();
    expect(find.text('Conflitti da esaminare: 2'),findsNothing);
    expect(tester.takeException(),isNull);
  });

  test('W05 spread excludes Meta and preserves unavailable values',(){
    final rows=previewEngineRows('demo-a','1');
    expect(rows.length,4);
    expect(previewSpread(rows),closeTo(.06,1e-12));
    expect(previewSpread([...rows.take(3),const PreviewEngineRow('Meta AI',.99)]),closeTo(.06,1e-12));
    final partial=previewEngineRows('demo-b','1');
    expect(partial.where((r)=>r.available).length,2);
    expect(previewSpread(partial),closeTo(.03,1e-12));
    expect(previewSpread(previewEngineRows('demo-b','Over 1.5')),isNull);
    expect(previewEngineRows('demo-c','1').every((r)=>!r.available),isTrue);
  });
  testWidgets('W05 engine comparison switches market without real data',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Motori AI')));
    await tester.pumpAndSettle();
    expect(find.text('Confronto motori AI'),findsOneWidget);
    expect(find.text('Motori di base disponibili: 3/3'),findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip,'Gol'));
    await tester.pumpAndSettle();
    expect(find.text('Scostamento massimo demo: 13.0 pp'),findsOneWidget);
    await tester.tap(find.byKey(const Key('web-engine-fixture')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Città Nord – Valle Sud').last);
    await tester.pumpAndSettle();
    expect(find.text('N/D'),findsNWidgets(4));
    expect(find.text('Scostamento non calcolabile'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W04 demo normalization and missing/insufficient evidence',(){
    final first=previewFixtures.first;
    expect(first.baseline!.reduce((a,b)=>a+b),closeTo(1,1e-12));
    expect(first.frequency!.reduce((a,b)=>a+b),closeTo(1,1e-12));
    expect(previewFixtures[1].frequency,isNull);
    expect(previewFixtures[2].baseline,isNull);
  });
  testWidgets('W04 demo calendar filters and opens missing-quote detail',(tester)async{
    tester.view.physicalSize=const Size(1280,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Calendario')));
    await tester.pumpAndSettle();
    expect(find.text('3 partite dimostrative'),findsOneWidget);
    await tester.enterText(find.byKey(const Key('web-demo-search')),'Città');
    await tester.pumpAndSettle();
    expect(find.text('1 partite dimostrative'),findsOneWidget);
    await tester.tap(find.text('Città Nord – Valle Sud'));
    await tester.pumpAndSettle();
    expect(find.text('Terna mancante: nessuna analisi.'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('W02 desktop navigation and empty-state research', (tester) async{
    tester.view.physicalSize=const Size(1280,800);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    expect(find.byType(NavigationRail),findsOneWidget);
    expect(find.text('Centro analisi'),findsNothing);
    expect(find.text('Moduli di analisi'),findsOneWidget);
    await tester.tap(find.descendant(of:find.byType(NavigationRail),matching:find.text('Quote Lab')));
    await tester.pumpAndSettle();
    expect(find.text('Confronto indipendente 1X2'),findsOneWidget);
    expect(find.text('Evidenza insufficiente'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('W02 mobile uses drawer and does not overflow', (tester) async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GoalVdLineWebPreview());
    expect(find.byType(NavigationRail),findsNothing);
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of:find.byType(Drawer),matching:find.text('Calendario')));
    await tester.pumpAndSettle();
    expect(find.text('Calendario partite'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  test('W24C fixed protocol example is coherent and non-live',(){
    final packet=loadSyntheticExchangeExample();
    expect(packet.fixtureId,900000001);
    expect(packet.values['meta']!['1'],closeTo(.44375,1e-10));
    expect(packet.allowedForLiveSelection,isFalse);
  });
  for(final size in [const Size(390,844),const Size(768,1024),const Size(1280,900)]){
    testWidgets('W24C protocol panel at ${size.width}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home:Scaffold(body:
        SingleChildScrollView(child:SyntheticExchangePanel()))));
      expect(find.byKey(const Key('synthetic-exchange-meta')),findsNothing);
      await tester.tap(find.byKey(const Key('synthetic-exchange-load')));
      await tester.pumpAndSettle();
      expect(find.text('12 mercati · schema verificato · solo test'),findsOneWidget);
      expect(find.text('Meta · 44.4%'),findsOneWidget);
      await tester.tap(find.byKey(const Key('synthetic-exchange-market')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GOAL').last);
      await tester.pumpAndSettle();
      expect(find.text('Meta · 54.4%'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }

  test('W25 independent negative cases fail closed without contaminating either lab',(){
    final insufficient=runHistoricalDiagnostic(insufficient:true);
    expect(insufficient.sampleSize,60);
    expect(insufficient.days,20);
    expect(insufficient.frequency,isNull);
    expect(insufficient.candidate,isNull);
    final incompatible=runIntermarketDiagnostic(incompatible:true);
    expect(incompatible.base.coherent,isFalse);
    expect(incompatible.base.ranges,isEmpty);
    expect(incompatible.summary.cross,isEmpty);
    expect(runHistoricalDiagnostic().candidate,isNotNull);
    expect(runIntermarketDiagnostic().base.coherent,isTrue);
  });
  for(final size in [const Size(390,844),const Size(768,1024),const Size(1280,900)]){
    testWidgets('W25 independent lab guards at ${size.width}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      Future<void> tapVisible(Finder f)async{
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }
      if(size.width>=900){
        await tapVisible(find.descendant(of:find.byType(NavigationRail),matching:find.text('Quote Lab')));
      }else{
        await tapVisible(find.byType(DrawerButton));
        await tapVisible(find.descendant(of:find.byType(Drawer),matching:find.text('Quote Lab')));
      }
      await tapVisible(find.byKey(const Key('native-historical-check')));
      await tapVisible(find.byKey(const Key('native-historical-details')));
      expect(find.text('1 · Frequenza sintetica: 33.3%'),findsOneWidget);
      expect(find.text('X · Frequenza sintetica: 33.3%'),findsOneWidget);
      expect(find.text('2 · Frequenza sintetica: 33.3%'),findsOneWidget);
      await tapVisible(find.byKey(const Key('historical-negative-case')));
      expect(find.byKey(const Key('native-historical-details')),findsNothing);
      await tapVisible(find.byKey(const Key('native-historical-check')));
      expect(find.text('Campione demo insufficiente: 60 osservazioni · nessuna stima.'),findsOneWidget);
      await tapVisible(find.byKey(const Key('lab-intermarket')));
      await tapVisible(find.byKey(const Key('native-intermarket-check')));
      expect(find.text('Vincoli demo elaborati: 8. Nessuna stima reale.'),findsOneWidget);
      await tapVisible(find.byKey(const Key('native-intermarket-details')));
      expect(find.text('Vincolo · 0-0: 20.0% – 20.0%'),findsOneWidget);
      expect(find.text('Quota normalizzata · GOAL: 40.0%'),findsOneWidget);
      await tapVisible(find.byKey(const Key('intermarket-negative-case')));
      expect(find.byKey(const Key('native-intermarket-details')),findsNothing);
      await tapVisible(find.byKey(const Key('native-intermarket-check')));
      expect(find.text('Vincoli demo non coerenti.'),findsOneWidget);
      expect(find.byKey(const Key('native-intermarket-details')),findsNothing);
      expect(tester.takeException(),isNull);
    });
  }

  test('W26 fixed fixture reminders reject duplicates and untrusted copies',(){
    final archive=DemoPersonalArchive();
    final marker=demoFixtureMarkers.firstWhere((r)=>r.fixtureId=='demo-c');
    expect(archive.selected.add(marker),isTrue);
    expect(archive.selected.add(marker),isFalse);
    expect(archive.selected.add(DemoSavedSelection(marker.id,marker.fixtureId,marker.fixture,
      marker.country,marker.competition,marker.market)),isFalse);
    expect(archive.selected.groups['demo-c']!.single.market,'Promemoria demo — nessun pronostico');
    expect(archive.create('Seconda prova'),isTrue);
    expect(archive.selected.rows,isEmpty);
    expect(archive.selected.add(marker),isTrue);
  });
  for(final size in [const Size(390,844),const Size(768,1024),const Size(1280,900)]){
    testWidgets('W26 section calendar return and personal reminder at ${size.width}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      Future<void> tapVisible(Finder f)async{
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(),isNull);
      }
      await tapVisible(find.byKey(const Key('web-all-modules')));
      await tapVisible(find.text('Combinazioni AI'));
      await tapVisible(find.byKey(const Key('module-calendar-demo')));
      await tapVisible(find.text('Città Nord – Valle Sud'));
      expect(find.text('Servizio non attivo'),findsOneWidget);
      expect(find.text('Partita demo selezionata: Città Nord – Valle Sud'),findsOneWidget);
      await tapVisible(find.byKey(const Key('module-fixture-detail')));
      expect(tester.widget<Text>(find.byKey(const Key('web-detail-fixture'))).data,'Città Nord – Valle Sud');
      await tapVisible(find.byKey(const Key('web-detail-save-marker')));
      expect(find.text('Promemoria demo salvato.'),findsOneWidget);
      await tapVisible(find.byKey(const Key('web-detail-save-marker')));
      expect(find.text('Promemoria demo già presente.'),findsOneWidget);
      await tapVisible(find.byKey(const Key('web-detail-personal')));
      expect(find.text('2 partite · 3 selezioni'),findsOneWidget);
      await tapVisible(find.byKey(const ValueKey('demo-group-0-demo-c')));
      expect(find.text('Promemoria demo — nessun pronostico'),findsOneWidget);
    });
  }
  for(final size in [const Size(390,844),const Size(1280,900)]){
    testWidgets('W32A direct reminder destination across unavailable sections at ${size.width}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      Future<void> tapVisible(Finder f)async{
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(),isNull);
      }
      await tapVisible(find.byKey(const Key('dashboard-personal')));
      await tester.ensureVisible(find.byKey(const Key('demo-list-name')));
      await tester.enterText(find.byKey(const Key('demo-list-name')),'Seconda lista');
      await tapVisible(find.byKey(const Key('demo-list-create')));
      await tapVisible(find.text('Torna alle sezioni'));
      for(final name in ['Crea Schedina','Combinazioni AI','X Premium','Analisi Live AI','Risultati del Giorno','Possibili Marcatori']){
        await tapVisible(find.text(name));
        await tapVisible(find.byKey(const Key('module-calendar-demo')));
        await tapVisible(find.text('Città Nord – Valle Sud'));
        expect(find.text('Servizio non attivo'),findsOneWidget);
        final destination=find.byKey(const Key('reminder-destination'));
        expect(tester.widget<DropdownButton<int>>(destination).items!.length,2);
        tester.widget<DropdownButton<int>>(destination).onChanged!(name=='Crea Schedina'?0:1);
        await tester.pumpAndSettle();
        await tapVisible(find.byKey(const Key('module-save-marker')));
        expect(find.text(name=='Crea Schedina'||name=='Combinazioni AI'?
          'Promemoria demo salvato.':'Promemoria demo già presente.'),findsOneWidget);
        await tapVisible(find.text('Torna alle sezioni'));
      }
      await tapVisible(find.text('Le mie schedine'));
      expect(find.text('1 partite · 1 selezioni'),findsOneWidget);
      expect(find.text('0 mercati demo · 1 promemoria'),findsOneWidget);
      await tapVisible(find.widgetWithText(ChoiceChip,'Archivio demo'));
      expect(find.text('2 partite · 3 selezioni'),findsOneWidget);
      expect(find.text('2 mercati demo · 1 promemoria'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }
  test('W32B demo backup roundtrip and atomic rejection',(){
    final source=DemoPersonalArchive();
    source.selected.add(demoFixtureMarkers.first);
    expect(source.create('Seconda lista'),isTrue);
    source.selected.add(demoSavedSelections.last);
    final backup=source.exportBackup();
    final target=DemoPersonalArchive();
    expect(target.restoreBackup(backup,confirmed:false),isFalse);
    expect(target.lists.length,1);
    expect(target.restoreBackup(backup,confirmed:true),isTrue);
    expect(target.exportBackup(),backup);
    expect(identical(target.selected.rows.single,demoSavedSelections.last),isTrue);
    final invalid=<String>['bad', 'x'*16001];
    Map<String,dynamic> decoded()=>jsonDecode(backup) as Map<String,dynamic>;
    invalid.add(jsonEncode(decoded()..['selected']=99));
    invalid.add(jsonEncode(decoded()..['schema']='real'));
    final unknown=decoded();unknown['lists'][1]['items']=['real-fixture-123'];
    invalid.add(jsonEncode(unknown));
    final duplicate=decoded();duplicate['lists'][1]['items']=['demo-s3','demo-s3'];
    invalid.add(jsonEncode(duplicate));
    final names=decoded();names['lists'][1]['name']='ARCHIVIO DEMO';
    invalid.add(jsonEncode(names));
    for(final input in invalid){
      expect(target.restoreBackup(input,confirmed:true),isFalse);
      expect(target.exportBackup(),backup);
    }
  });
  testWidgets('W32B explicit backup restore in personal archive',(tester)async{
    final archive=DemoPersonalArchive();
    final source=DemoPersonalArchive()..create('Ripristinata');
    source.selected.add(demoFixtureMarkers.first);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(
      child:PreviewPersonalLists(archive:archive)))));
    Future<void> tapVisible(Finder f)async{
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect(tester.takeException(),isNull);
    }
    await tapVisible(find.byKey(const Key('demo-backup-panel')));
    await tapVisible(find.byKey(const Key('demo-backup-export')));
    expect(tester.widget<SelectableText>(find.byKey(const Key('demo-backup-json'))).data,archive.exportBackup());
    final input=find.byKey(const Key('demo-backup-input'));
    final restore=find.byKey(const Key('demo-backup-restore'));
    await tester.ensureVisible(input);
    await tester.enterText(input,source.exportBackup());
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(restore).onPressed,isNull);
    await tapVisible(find.byKey(const Key('demo-backup-confirm')));
    await tapVisible(restore);
    expect(find.text('Copia demo ripristinata.'),findsOneWidget);
    expect(archive.exportBackup(),source.exportBackup());
    expect(tester.widget<OutlinedButton>(restore).onPressed,isNull);
  });
  for(final size in [const Size(320,640),const Size(390,844),const Size(768,1024),const Size(1280,900)]){
    testWidgets('W36A compact home actions and full title at ${size.width}',(tester)async{
      tester.view.physicalSize=size;
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GoalVdLineWebPreview());
      expect(find.text('GoalVdLine Web'),findsOneWidget);
      expect(find.text('Anteprima locale'),findsNothing);
      final keys=['dashboard-create','dashboard-combinations','dashboard-analysis','dashboard-x',
        'dashboard-live','dashboard-results','dashboard-scorers','dashboard-personal'];
      for(final key in keys){
        final finder=find.byKey(Key(key));
        expect(finder,findsOneWidget);
        expect(tester.getSize(finder).height,lessThan(120));
      }
      final first=find.byKey(const Key('dashboard-create'));
      final second=find.byKey(const Key('dashboard-combinations'));
      expect(tester.getTopLeft(first).dy,tester.getTopLeft(second).dy);
      expect(tester.getTopLeft(second).dx,greaterThan(tester.getTopLeft(first).dx));
      expect(first.hitTestable(),findsOneWidget);
      expect(find.byKey(const Key('dashboard-analysis')).hitTestable(),findsOneWidget);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(find.text('Servizio non attivo'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }
}
