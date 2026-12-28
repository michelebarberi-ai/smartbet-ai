import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/widgets/goalvdline_result_learning_panel.dart';

void main() {
  testWidgets(
    'Lazy 1X2 comparison starts on the same fixtures, shows no made-up percentages',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GoalVdLineResultLearningPanel(
                history: const [],
                asOf: DateTime.utc(2026, 12, 27),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Simulatore'), findsNothing);
      await tester.tap(find.text('Verifica 1X2 dei quattro motori'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dal 1/12/2026'), findsOneWidget);
      expect(find.text('Simulatore'), findsOneWidget);
      expect(find.textContaining('Servono almeno 100'), findsNWidgets(4));
      expect(find.textContaining('NaN'), findsNothing);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.textContaining('Con campioni diversi'), findsOneWidget);
      expect(find.text('Pareggio e vincente separati'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sign-trial')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Correzione 1X2 congiunta').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<bool>>(find.byKey(const Key('sign-trial')))
            .value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
