import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/widgets/goalvdline_public_participation_card.dart';
import 'package:smartbet_ai_new/services/goalvdline_central_learning_outbox.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('B82: sync action is hidden until explicit local consent, and can be cancelled', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final outbox = GoalVdLineCentralLearningOutbox.instance;
    await outbox.setConsent(false);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: GoalVdLinePublicParticipationCard(),
      )),
    ));
    await tester.pumpAndSettle();
    final action = find.byKey(const Key('b82-public-sync-manual'));
    expect(action, findsNothing);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acconsento'));
    await tester.pumpAndSettle();
    expect(action, findsOneWidget);
    expect(find.text('Previsioni locali in coda: 0'), findsOneWidget);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Inviare un lotto di previsioni?'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(find.text('Inviare un lotto di previsioni?'), findsNothing);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoca'));
    await tester.pumpAndSettle();
    expect(action, findsNothing);
    expect(outbox.consentGranted, isFalse);
  });
}
