import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/models/smartbet_origin.dart';
import 'package:smartbet_ai_new/services/smartbet_run_counts.dart';
import 'package:smartbet_ai_new/widgets/smartbet_origin_panel.dart';

void main() {
  testWidgets('separate run counts expand on a narrow phone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = SmartBetRunCounts.instance;
    final at = DateTime.utc(2026, 12, 10, 14);
    await store.add(const SmartBetOrigin(SmartBetSource.advanced), at: at);
    await store.add(
      const SmartBetOrigin(
        SmartBetSource.fallback,
        issue: SmartBetIssue.network,
      ),
      at: at,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: SingleChildScrollView(child: SmartBetOriginPanel(asOf: at)),
          ),
        ),
      ),
    );
    expect(find.textContaining('50,0%'), findsNothing);
    await tester.tap(find.text('Origine delle analisi SmartBet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 analisi su 2 (50,0%)'), findsOneWidget);
    expect(
      find.textContaining('Connessione al servizio interrotta'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
