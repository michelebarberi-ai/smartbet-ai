import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/widgets/menu_grid.dart';
import 'package:smartbet_ai_new/screens/saved_items_hub_screen.dart';

void main() {
  testWidgets('B82: one home entry exposes all saved sections without data migration',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: MenuGrid())),
    ));
    final entry = find.text('Le mie\nSchedine');
    expect(entry, findsOneWidget);
    expect(find.text('Pronostici\nSalvati'), findsNothing);
    expect(find.text('Revisione\nSchedina GoalVdLine'), findsNothing);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(SavedItemsHubScreen), findsOneWidget);
    expect(find.text('Schedine personali'), findsOneWidget);
    expect(find.text('Revisione schedina'), findsOneWidget);
    expect(find.text('Pronostici salvati'), findsOneWidget);
  });
}
