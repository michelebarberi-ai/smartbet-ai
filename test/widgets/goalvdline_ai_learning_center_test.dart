import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../lib/screens/goalvdline_ai_learning_center.dart';
import '../../lib/services/goalvdline_brain_memory.dart';
import '../../lib/services/smartbet_analysis_history_store.dart';

final kickoff = DateTime.utc(2025, 1, 2, 15);
final before = kickoff.subtract(const Duration(hours: 2));
final after = kickoff.add(const Duration(hours: 3));

BrainForecast forecast(int id, {String market = '1', String version = 'v1',
  SmartBetAnalysisEngine engine = SmartBetAnalysisEngine.smartBet}) =>
  BrainForecast(engine: engine, fixtureId: id, modelVersion: version,
    parameterVersion: 'p1', market: market, country: 'Italy', league: 'Serie A',
    kickoff: kickoff, recordedAt: before, inputsKnownAt: before, probability: .8);
BrainOutcome outcome(int id, {int h = 1}) =>
  BrainOutcome(fixtureId: id, homeGoals: h, awayGoals: 0, kickoff: kickoff,
    knownAt: after, source: 'synthetic');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = BrainMemoryStore.instance;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('inventory separates versions and markets; pending and quarantine are not hits', () async {
    for (final f in [
      forecast(1), forecast(1, market: 'OVER 2.5'),
      forecast(2), forecast(3), forecast(1, version: 'v2'),
      forecast(1, engine: SmartBetAnalysisEngine.diego),
    ]) {
      await store.capture(f, observedAt: before);
    }
    await store.settle(outcome(1), observedAt: after);
    await store.settle(outcome(3), observedAt: after);
    await store.settle(outcome(3, h: 0), observedAt: after);
    final rows = await store.inventory(asOf: after.add(const Duration(seconds: 1)));
    expect(rows.length, 4);
    final a = rows.singleWhere((r) => r.modelVersion == 'v1' &&
      r.market == '1' && r.engine == SmartBetAnalysisEngine.smartBet);
    expect(a.recorded, 3);
    expect(a.resolved, 1);
    expect(a.pending, 1);
    expect(a.excluded, 1);
    expect(a.brier, closeTo(.04, 1e-12));
    expect(rows.singleWhere((r) => r.market == 'OVER 2.5').brier,
      closeTo(.64, 1e-12));
    final prior = await store.inventory(asOf: before);
    expect(prior.every((r) => r.brier == null), isTrue);
  });

  testWidgets('denied session does not display any archive data', (tester) async {
    await tester.pumpWidget(MaterialApp(home:
      GoalVdLineAiLearningCenter(verifySession: () async => false,
        readInventory: (_) async => throw StateError('Denied session must not read'))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sessione non valida'), findsOneWidget);
    expect(find.text('SmartBet AI'), findsNothing);
  });

  testWidgets('archive timeout ends loading without invented metrics', (tester) async {
    final pending = Completer<List<BrainMemorySegment>>();
    await tester.pumpWidget(MaterialApp(home:
      GoalVdLineAiLearningCenter(verifySession: () async => true,
        readInventory: (_) => pending.future)));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(find.textContaining('Verifica o archivio non disponibile'), findsOneWidget);
    expect(find.textContaining('Previsioni registrate'), findsNothing);
    pending.complete(const <BrainMemorySegment>[]);
    await tester.pump();
    expect(find.textContaining('Verifica o archivio non disponibile'), findsOneWidget);
  });

  testWidgets('verified owner sees honest empty state and can change engine', (tester) async {
    await tester.pumpWidget(MaterialApp(home:
      GoalVdLineAiLearningCenter(verifySession: () async => true,
        readInventory: (_) async => const <BrainMemorySegment>[])));
    await tester.pumpAndSettle();
    expect(find.textContaining('Previsioni registrate: 0'), findsOneWidget);
    expect(find.textContaining('Nessuna esperienza registrata'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Diego AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('B92_DIEGO_CONTEXT_V1'), findsOneWidget);
    expect(find.textContaining('Previsioni registrate: 0'), findsOneWidget);
  });
}
