import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:smartbet_ai_new/screens/combinations_ai_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('B80: Altri groups selectable observational markets safely',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.view.physicalSize = const Size(1100, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(home: CombinationsAiScreen()),
    );
    await tester.pumpAndSettle();

    final altri = find.text('Altri');
    await tester.ensureVisible(altri);
    await tester.tap(altri);
    await tester.pumpAndSettle();

    expect(find.text('Risultato 1° tempo'), findsOneWidget);
    expect(find.text('Risultato 2° tempo'), findsOneWidget);
    expect(find.text('Multigol speciali'), findsOneWidget);
    expect(find.text('Combo Tempi/Finale'), findsOneWidget);
    expect(find.text('Speciali Gol'), findsOneWidget);
    expect(find.text('Calci d’angolo'), findsNothing);
    expect(find.text('Tiri in porta'), findsNothing);

    await tester.ensureVisible(find.text('Risultato 1° tempo'));
    await tester.tap(find.text('Risultato 1° tempo'));
    await tester.pumpAndSettle();
    expect(find.text('1° tempo: X'), findsOneWidget);
    await tester.ensureVisible(find.text('1° tempo: X'));
    await tester.tap(find.text('1° tempo: X'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '1° tempo: X')).selected, isTrue);
    expect(find.textContaining('mercato selezionato · solo osservazione'),
        findsOneWidget);

    await tester.ensureVisible(find.text('Multigol speciali'));
    await tester.tap(find.text('Multigol speciali'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('b83-market-MULTIGOL 1T 1-2')), findsNothing);
    final multiGroup = find.byKey(const Key('b83-group-multi-1t'));
    await tester.ensureVisible(multiGroup);
    await tester.tap(multiGroup);
    await tester.pumpAndSettle();
    expect(find.text('Multigol 1° tempo 1-2'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('b83-market-MULTIGOL 1T 1-2')));
    await tester.tap(find.byKey(const Key('b83-market-MULTIGOL 1T 1-2')));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(
      find.byKey(const Key('b83-market-MULTIGOL 1T 1-2'))).selected, isTrue);

    await tester.ensureVisible(find.text('Combo Tempi/Finale'));
    await tester.tap(find.text('Combo Tempi/Finale'));
    await tester.pumpAndSettle();
    final htftGroup = find.byKey(const Key('b83-group-htft'));
    await tester.ensureVisible(htftGroup);
    await tester.tap(htftGroup);
    await tester.pumpAndSettle();
    expect(find.text('Parziale/Finale X/1'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('b83-market-HTFT X/1')));
    await tester.tap(find.byKey(const Key('b83-market-HTFT X/1')));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(
      find.byKey(const Key('b83-market-HTFT X/1'))).selected,
        isTrue);

    await tester.ensureVisible(find.text('Risultato partita'));
    await tester.tap(find.text('Risultato partita'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, '1'));
    await tester.tap(find.widgetWithText(ChoiceChip, '1'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '1')).selected, isTrue);
    expect(find.textContaining('mercato selezionato · solo osservazione'),
        findsNothing);
  });
}
