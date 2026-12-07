import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/web_preview/goalvdline_web_preview.dart';
import 'package:smartbet_ai_new/web_preview/preview_research.dart';

void main(){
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
}
