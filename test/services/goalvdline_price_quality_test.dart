import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbet_ai_new/services/goalvdline_prediction_quality.dart';
import 'package:smartbet_ai_new/services/goalvdline_quoted_archive.dart';
import 'package:smartbet_ai_new/services/goalvdline_quoted_markets.dart';
import 'package:smartbet_ai_new/services/odds_service.dart';
import 'package:smartbet_ai_new/services/smartbet_analysis_history_store.dart';
import 'package:smartbet_ai_new/services/smartbet_historical_calibration_service.dart';
import 'package:smartbet_ai_new/services/smartbet_shadow_learning_store.dart';
import 'package:smartbet_ai_new/widgets/goalvdline_public_learning_card.dart';

final kickoff = DateTime.utc(2026, 12, 1, 18);
final seen = kickoff.subtract(const Duration(hours: 2));
final end = kickoff.add(const Duration(hours: 4));

SmartBetAnalysisRecord record(
  int id, {
  SmartBetAnalysisEngine engine = SmartBetAnalysisEngine.smartBet,
  double? odd = 1.40,
  DateTime? captured,
  DateTime? known,
  bool? qualified,
  String market = '1',
  int home = 1,
  double? probability = .7,
}) => SmartBetAnalysisRecord(
  engine: engine,
  fixtureId: id,
  homeTeam: 'A',
  awayTeam: 'B',
  league: 'L',
  country: 'IT',
  matchDate: kickoff,
  market: market,
  probability: probability,
  smartScore: 70,
  confidence: null,
  classification: null,
  qualified: qualified,
  sources: const [SmartBetAnalysisSource.aiCoupon],
  prospectiveEligible: true,
  status: home == 1
      ? SmartBetAnalysisStatus.correct
      : SmartBetAnalysisStatus.wrong,
  actualHomeGoals: home,
  actualAwayGoals: 0,
  firstSeenAt: captured ?? seen,
  lastSeenAt: end,
  resolvedAt: known ?? end,
  quotedOdd: odd,
);

GoalVdLineQuotedPick pick({
  String engine = 'diego',
  double odd = 1.5,
  DateTime? time,
  DateTime? game,
}) => GoalVdLineQuotedPick(
  fixtureId: 1,
  engine: engine,
  market: 'OVER 2.5',
  source: 'analysis',
  captured: time ?? seen,
  kickoff: game ?? kickoff,
  probability: .73,
  original: .76,
  odd: odd,
);

FixtureMarketOdds quotes(
  Map<String, double> odds, {
  int fixtureId = 1,
  String? outcome,
}) => FixtureMarketOdds(
  fixtureId: fixtureId,
  matchWinner: null,
  bookmakerCount: 1,
  bestByOutcome: {
    for (final e in odds.entries)
      e.key: BestOdd(
        outcome: outcome ?? e.key,
        odd: e.value,
        bookmakerId: 3,
        bookmakerName: 'Test',
      ),
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'All four engines use the same price eligibility and never borrow prices',
    () {
      final prices = GoalVdLineQuotedMarkets(
        fixtureId: 1,
        catalogue: quotes({
          'OVER 0.5': 1.06,
          'UNDER 4.5': 1.20,
          'OVER 1.5': 1.34,
          '1X': 1.75,
          '1': 9.2,
        }),
      );
      final raw = {
        'OVER 0.5': .99,
        'UNDER 4.5': .91,
        'OVER 1.5': .81,
        '1X': .79,
        '1': .71,
      };
      final alternative = prices.best(raw);
      expect(alternative?.market, 'OVER 1.5');
      expect(alternative?.price.odd, 1.34);
      expect(alternative?.probability, .81);
      expect(raw['OVER 0.5'], .99);
      expect(prices.best(raw, officialMarket: 'UNDER 4.5'), isNull);
      expect(prices.best(raw, officialMarket: '1X')?.market, '1X');
      expect(prices.best({'1': .649, '1X': double.nan, 'X2': .92}), isNull);
      expect(prices.best({'1X': .65})?.price.odd, 1.75);
      expect(prices.best({'1X': .72, '1': .72})?.market, '1');
    },
  );

  test(
    'Wrong game, incorrect event, unusable price and explicit low price are rejected',
    () {
      for (final table in [
        quotes({'1': 1.65}, fixtureId: 2),
        quotes({'1': 1.65}, outcome: '2'),
        for (final v in [double.nan, double.infinity, -1.0, 1.19, 1.20])
          quotes({'1': v}),
      ]) {
        expect(
          GoalVdLineQuotedMarkets(fixtureId: 1, catalogue: table).priceFor('1'),
          isNull,
        );
      }
      final priced = GoalVdLineQuotedMarkets(
        fixtureId: 1,
        catalogue: quotes({'1': 1.6}),
        explicitMarket: '1',
        explicitOdd: 1.2,
      );
      expect(priced.priceFor('1'), isNull);
      expect(priced.priceFor('2'), isNull);
    },
  );

  test('Bands, duplicate suppression and prospective cutoff', () {
    expect(
      [null, 1.2, 1.21, 1.3, 1.5, 2.0].map(GoalVdLinePriceBand.of),
      GoalVdLinePriceBand.values,
    );
    final data = GoalVdLinePredictionQuality.fromHistory([
      record(1, odd: null),
      record(1, odd: 2, captured: seen.add(const Duration(minutes: 1))),
      record(2, odd: 1.2),
      record(3, odd: 1.21),
      record(3, odd: 1.21),
      record(4, engine: SmartBetAnalysisEngine.diego, qualified: false),
      record(5, engine: SmartBetAnalysisEngine.metaAi),
      record(6, engine: SmartBetAnalysisEngine.simulator),
      record(7, captured: kickoff),
      record(8, known: kickoff),
      record(9, known: end.add(const Duration(seconds: 1))),
    ], asOf: end);
    expect(data.verified.length, 4);
    expect(data.priced.single.fixtureId, 3);
  });

  test('The Brier score and calibration gap use matching denominators', () {
    final result = GoalVdLineAccuracy.fromRows([
      record(1),
      record(2, home: 0),
      record(3, probability: null),
    ]);
    expect(result.hitRate, 2 / 3);
    expect(result.measured, 2);
    expect(result.expected, .7);
    expect(result.observed, .5);
    expect(result.brier, closeTo(.29, 1e-10));
  });

  test(
    'No future result, current match, unpriced or cheap sample trains a priced candidate',
    () {
      final cutoff = end.add(const Duration(minutes: 1));
      final data = GoalVdLinePredictionQuality.fromHistory([
        for (int i = 1; i <= 50; i++) record(i, home: 0),
        record(51),
        record(52, odd: 1.2),
        record(53, odd: null),
        record(54, known: cutoff),
        record(55, known: cutoff.add(const Duration(minutes: 1))),
      ], asOf: cutoff);
      final model = const SmartBetHistoricalCalibrationService().evaluate(
        engine: SmartBetAnalysisEngine.smartBet,
        market: '1',
        probability: .8,
        asOf: cutoff,
        records: data.priced,
        fixtureId: 51,
      );
      expect(model.sampleSize, 50);
      expect(model.calibrated, closeTo(.7, 1e-10));
      expect(model.applied, isTrue);
    },
  );

  test('Legacy trials do not count as evidence for the new protocol', () {
    final prediction = SmartBetShadowPrediction(
      key: 'smartBet|1|1',
      engine: 'smartBet',
      market: '1',
      fixtureId: 1,
      predictedAt: seen,
      originalProbability: .8,
      calibratedProbability: .7,
      trainingSampleSize: 63,
      calibrationApplied: true,
      pricedTraining: true,
    );
    final encoded = prediction.toJson();
    expect(SmartBetShadowPrediction.fromJson(encoded).pricedTraining, isTrue);
    encoded.remove('pricedTraining');
    expect(SmartBetShadowPrediction.fromJson(encoded).pricedTraining, isFalse);
  });

  test(
    'Concurrent analysis freezes one price per engine and clears with history',
    () async {
      final archive = GoalVdLineQuotedArchive.instance;
      await Future.wait([
        archive.save([pick()]),
        archive.save([pick(odd: 2.55), pick(engine: 'simulator')]),
      ]);
      final rows = await archive.read();
      expect(rows.length, 2);
      expect(rows.singleWhere((p) => p.engine == 'diego').odd, 1.5);
      expect(rows.first.original, .76);
      expect(rows.first.probability, .73);
      await expectLater(
        archive.save([pick(time: kickoff)]),
        throwsArgumentError,
      );
      await expectLater(archive.save([pick(odd: 1.20)]), throwsArgumentError);
      await SmartBetAnalysisHistoryStore().clear();
      expect(await archive.read(), isEmpty);
    },
  );

  test('Settle the selected event only from a matching unambiguous score', () {
    GoalVdLineAccuracy settle(
      List<SmartBetAnalysisRecord> history, {
      DateTime? asOf,
      DateTime? game,
    }) => GoalVdLineQuotedResults.evaluate(
      picks: [
        pick(game: game),
        pick(game: game),
      ],
      history: history,
      asOf: asOf ?? end,
    )[SmartBetAnalysisEngine.diego]!;
    final result = settle([record(1)]);
    expect(result.count, 1);
    expect(result.hits, 0); // 1-0 means home won but over 2.5 failed.
    expect(settle([record(1), record(1, home: 0)]).count, 0);
    expect(settle([record(1)], asOf: kickoff).count, 0);
    expect(
      settle([record(1)], game: kickoff.add(const Duration(hours: 1))).count,
      0,
    );
  });

  testWidgets(
    'Home only shows priced rates and separates the research catalogue',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferences.getInstance();
      final rows = [
        record(1),
        record(2, odd: null, home: 0),
        record(3, odd: 1.2, home: 0),
        record(4, engine: SmartBetAnalysisEngine.metaAi),
        record(5, engine: SmartBetAnalysisEngine.simulator),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GoalVdLinePublicLearningCard(records: rows, asOf: end),
            ),
          ),
        ),
      );
      expect(
        find.textContaining('3 pronostici verificati · 1 con quota'),
        findsOneWidget,
      );
      expect(find.text('100.0%'), findsOneWidget);
      expect(find.text('33.3%'), findsNothing);
      expect(find.text('Nessun dato'), findsNWidgets(2));
      await tester.tap(find.text('Confronta mercati, quote e periodi'));
      await tester.pumpAndSettle();
      await tester.pump();
      expect(
        find.textContaining('Senza quota 1 · fino a 1,20 1'),
        findsOneWidget,
      );
      expect(find.textContaining('Lettura dello storico'), findsNothing);
      expect(
        find.textContaining('Confronto locale non disponibile'),
        findsNothing,
      );
      expect(find.textContaining('Simulatore · in attesa'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
