import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:smartbet_ai_new/screens/combinations_ai_screen.dart';

void main() {
  testWidgets('B83 collapsed groups and exclusive subgroup/family/single scope', (tester) async {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    tester.view.physicalSize = const Size(1100, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(home: CombinationsAiScreen()));
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    await tap(find.text('Altri'));
    await tap(find.text('Combo Tempi/Finale'));
    final group = find.byKey(const Key('b83-group-htft-U2.5'));
    final allGroup = find.byKey(const Key('b83-all-htft-U2.5'));
    final family = find.byKey(const Key('b81-all-comboTempi'));
    expect(allGroup, findsNothing);
    await tap(group);
    expect(find.byKey(const Key('b83-market-HTFT 1/2 U2.5')), findsNothing);
    expect(find.byKey(const Key('b83-market-HTFT 1/X U2.5')), findsOneWidget);
    await tap(allGroup);
    expect(tester.widget<ChoiceChip>(allGroup).selected, isTrue);
    expect(tester.widget<ChoiceChip>(family).selected, isFalse);
    await tap(family);
    expect(tester.widget<ChoiceChip>(allGroup).selected, isFalse);
    expect(tester.widget<ChoiceChip>(family).selected, isTrue);
    final threshold = find.byKey(const Key('b83-observation-min-60'));
    expect(threshold, findsOneWidget);
    await tap(threshold);
    expect(tester.widget<ChoiceChip>(threshold).selected, isTrue);
    expect(find.text('SMARTSCORE MINIMO'), findsNothing);
    final allThreshold = find.byKey(const Key('b83-observation-min-0'));
    await tap(allThreshold);
    expect(tester.widget<ChoiceChip>(allThreshold).selected, isTrue);
    await tap(find.byKey(const Key('b83-market-HTFT 1/X U2.5')));
    expect(find.byKey(const Key('b81-all-active')), findsNothing);
    expect(tester.widget<ChoiceChip>(family).selected, isFalse);
  });
}
