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
    expect(find.text('Simulatore'), findsNothing);
    await tester.tap(find.text('Analisi motori AI'));
    await tester.pumpAndSettle();
    expect(find.text('SmartBet AI'), findsOneWidget);
    expect(find.text('Simulatore'), findsOneWidget);
    expect(find.text('Poisson bivariata'), findsOneWidget);
    expect(find.text('4° Meta AI'), findsOneWidget);
    expect(find.text('Confronto 4 motori · stesso mercato'), findsOneWidget);
    expect(find.byKey(const Key('b83-four-engine-market')), findsOneWidget);
    expect(find.text('3° Simulatore'), findsOneWidget);
    expect(find.text('4° Meta'), findsOneWidget);
    expect(
      find.text('Non disponibile: Diego AI senza dati per questa analisi'),
      findsOneWidget,
    );
    expect(find.text('UNDER 5.5'), findsOneWidget);
    expect(find.textContaining('quote non entrano'), findsOneWidget);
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
    expect(find.textContaining('Non inventiamo una simulazione'), findsOneWidget);
  });
}
