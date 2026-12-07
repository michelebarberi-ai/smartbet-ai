import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/web_preview/goalvdline_web_preview.dart';

void main(){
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
