import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/models/analysis_result.dart';
import 'package:smartbet_ai_new/widgets/goalvdline_three_brains_expansion.dart';

void main() {
  AnalysisResult smart({int score = 60, double home = 0.85,
      double away = 2.10}) => AnalysisResult(
    smartScore: score,
    homeProbability: 16,
    drawProbability: 21,
    awayProbability: 63,
    prediction: score > 0 ? '2' : 'N/D',
    explanation: 'Dati simulati per test',
    valueBet: 'N/D',
    risk: 'Medio',
    expectedHomeGoals: home,
    expectedAwayGoals: away,
    dataConfidence: 52,
  );

  testWidgets('B63: simulation details are collapsed until tapped',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: GoalVdLineThreeBrainsExpansion(
          fixtureId: 17,
          smartBet: smart(),
          dual: null,
          selectedMarket: '2',
          selectedProbability: 63,
        ),
      )),
    ));
    expect(find.text('Analisi motori AI'), findsOneWidget);
    expect(find.byKey(const Key('b84-engine-3')), findsNothing);
    await tester.tap(find.text('Analisi motori AI'));
    await tester.pumpAndSettle();
    for (final engine in [1, 2, 3, 4]) {
      expect(find.byKey(Key('b84-engine-$engine')), findsOneWidget);
    }
    expect(find.text('Confronto 4 motori · stesso mercato'), findsOneWidget);
    expect(find.byKey(const Key('b83-four-engine-market')), findsOneWidget);
    expect(find.textContaining('Poisson bivariata'), findsNothing);
    final simulator = find.byKey(const Key('b84-engine-3'));
    await tester.ensureVisible(simulator);
    await tester.tap(find.text('3° Simulatore AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Poisson bivariata'), findsOneWidget);
    expect(find.text('UNDER 5.5'), findsOneWidget);
    expect(find.textContaining('quote non entrano'), findsOneWidget);
  });

  testWidgets('B86: detail panel opens with explicit non-verified selection',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: GoalVdLineThreeBrainsExpansion(
          fixtureId: 19, smartBet: smart(), dual: null,
          selectedMarket: '2', selectedProbability: 63,
          initiallyExpanded: true, selectionVerified: false,
        ),
      )),
    ));
    for (final engine in [1, 2, 3, 4]) {
      expect(find.byKey(Key('b84-engine-$engine')), findsOneWidget);
    }
    expect(find.textContaining('Stima sportiva non verificata'), findsOneWidget);
    expect(find.textContaining('Selezione ufficiale ·'), findsNothing);
  });

  testWidgets('B63: no valid expected goals shows no fake prediction',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: GoalVdLineThreeBrainsExpansion(
          fixtureId: 18,
          smartBet: smart(score: 0, home: 0, away: 0),
          dual: null,
          selectedMarket: 'N/D',
        ),
      )),
    ));
    await tester.tap(find.text('Analisi motori AI'));
    await tester.pumpAndSettle();
    expect(find.text('Dati sui gol attesi insufficienti'), findsOneWidget);
    final simulator = find.byKey(const Key('b84-engine-3'));
    await tester.ensureVisible(simulator);
    await tester.tap(find.text('3° Simulatore AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Non inventiamo una simulazione'), findsOneWidget);
  });
}
