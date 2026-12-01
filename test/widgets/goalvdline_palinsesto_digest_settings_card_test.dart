import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/widgets/goalvdline_palinsesto_digest_settings_card.dart';

import 'package:smartbet_ai_new/services/goalvdline_palinsesto_digest_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_palinsesto_digest_registration.dart';

class _FakeRegistration extends GoalVdLinePalinsestoDigestRegistration {
  final bool Function() onSubscribe;
  final void Function() onUnsubscribe;
  _FakeRegistration(this.onSubscribe, this.onUnsubscribe);
  @override
  Future<GoalVdLinePalinsestoRegistrationResult> subscribe({
    required int hour, required int minute,
    String serverUrl = 'https://goalvdline-learning-api.onrender.com',
  }) async {
    final ok = onSubscribe();
    return GoalVdLinePalinsestoRegistrationResult(
      success: ok, pushActive: ok,
      message: ok ? 'Registrato' : 'Registrazione fallita',
    );
  }
  @override
  Future<GoalVdLinePalinsestoRegistrationResult> unsubscribe({
    String serverUrl = 'https://goalvdline-learning-api.onrender.com',
  }) async {
    onUnsubscribe();
    return const GoalVdLinePalinsestoRegistrationResult(
      success: true, pushActive: false, message: 'Revoca confermata',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('B72: morning schedule is presented without daily coupon', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: GoalVdLinePalinsestoDigestSettingsCard(),
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Riepilogo quotidiano del palinsesto'), findsOneWidget);
    expect(find.byKey(const Key('b72-daily-fixture-digest-time')), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    expect(find.textContaining('non attiva ancora la notifica push'), findsOneWidget);
    expect(find.textContaining('Non genera automaticamente schedine'), findsOneWidget);
    expect(find.text('Desidero una schedina ogni giorno'), findsNothing);
  });

  testWidgets('B82: explicit registration retry respects preference and does not claim delivery', (tester) async {
    await const GoalVdLinePalinsestoDigestPreferencesStore().save(
      const GoalVdLinePalinsestoDigestPreferences(requested: true),
    );
    var subscriptions = 0;
    var cancellations = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: GoalVdLinePalinsestoDigestSettingsCard(
          registrationFactory: () => _FakeRegistration(
            () => ++subscriptions > 1, () => cancellations++,
          ),
        ),
      )),
    ));
    await tester.pumpAndSettle();
    expect(subscriptions, 0);
    final retry = find.byKey(const Key('b82-digest-retry'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(subscriptions, 1);
    expect(find.text('Registrazione fallita'), findsOneWidget);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(subscriptions, 2);
    expect(find.textContaining('Consegna della notifica da verificare'), findsOneWidget);
    expect(cancellations, 0);
    final toggle = find.byKey(const Key('b72-request-daily-fixture-digest'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(cancellations, 1);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(cancellations, 2);
    expect(subscriptions, 2);
  });
}
