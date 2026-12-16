import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/screens/goalvdline_daily_simulator_screen.dart';
import 'package:smartbet_ai_new/services/goalvdline_b92_fixture_evidence.dart';
import 'package:smartbet_ai_new/services/goalvdline_daily_simulator_history.dart';
import 'package:smartbet_ai_new/services/goalvdline_daily_simulator_run.dart';
import 'package:smartbet_ai_new/services/goalvdline_daily_simulator_memory.dart';
import 'package:smartbet_ai_new/widgets/menu_grid.dart';

final now = DateTime.utc(2026,12,16,10);

MatchModel fixture({String country='Italy',String league='Serie A'}) => MatchModel.fromApi({
  'fixture': {'id':1,'date':now.add(const Duration(hours:5)).toIso8601String(),
    'status':{'short':'NS'}},
  'league': {'id':1,'name':league,'country':country,'season':2026},
  'teams': {'home':{'id':1,'name':'Squadra A'},'away':{'id':2,'name':'Squadra B'}},
});

Map<String,dynamic> observation(int id) => {
  'fixture': {'id':id,'date':now.subtract(const Duration(days:3)).toIso8601String(),
    'status':{'short':'FT'}},
  'league':{'id':1,'season':2026},
  'teams':{'home':{'id':1},'away':{'id':2}},
  'goals':{'home':2,'away':1},
  'statistics':[
    {'team':{'id':1},'statistics':[{'type':'Shots on Goal','value':6}]},
    {'team':{'id':2},'statistics':[{'type':'Shots on Goal','value':4}]},
  ],
};

DailySimulatorRunService service({bool withEvidence=true,DailySimulatorMemory? memory}) {
  final cache = B92FixtureEvidenceCache();
  if (withEvidence) cache.ingest([for(var i=100;i<120;i++) observation(i)],
    observedAt:now.subtract(const Duration(days:1)));
  final history = DailySimulatorHistory(cache:cache,clock:()=>now,coolingDown:()=>false,
    loadSeason:(_,__) async => [],loadDetails:(_) async => []);
  // Use the real autonomous calculation without spinning up an isolate
  // inside the widget tester's virtual clock. Isolate QA is in the service tests.
  return DailySimulatorRunService(history:history,clock:()=>now,memory:memory,
    worker:(input) async => simulateDailyFixture(input));
}

void size(WidgetTester tester) {
  tester.view.physicalSize = const Size(390,844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// A lazy ListView may build a widget before it is actually on screen.
/// Flush layout after scrolling, and verify that taps can reach the target.
Future<void> reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 180,
      scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.3);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

void main() {
  testWidgets('menu replaces the old tile; opening does not start network work', (tester) async {
    size(tester);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:MenuGrid())));
    final tile = find.text('Simulazione\nPartite AI');
    expect(tile,findsOneWidget);
    expect(find.text('Risultati del\nGiorno'),findsNothing);
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(GoalVdLineDailySimulatorScreen),findsOneWidget);
    expect(find.text('Avvia simulazione'),findsOneWidget);
    expect(find.byKey(const Key('dailySimulatorProgress')),findsNothing);
  });

  testWidgets('renders verified reports, honest shortfall and expandable phase details', (tester) async {
    size(tester);
    var loads=0;
    await tester.pumpWidget(MaterialApp(home:GoalVdLineDailySimulatorScreen(
      initialDate:now, service:service(),
      loadCalendar:(_) async {loads++; return [fixture()];},
    )));
    expect(loads,0);
    await tester.tap(find.byKey(const Key('dailySimulatorStart')));
    await tester.pumpAndSettle();
    expect(loads,1);
    expect(find.text('1/5 partite simulate'),findsOneWidget);
    expect(find.text('20.000 simulazioni completate'),findsOneWidget);
    expect(find.textContaining('Storico verificato insufficiente'),findsOneWidget);
    await reveal(tester, find.text('Squadra A – Squadra B'));
    expect(find.text('Squadra A – Squadra B'),findsOneWidget);
    expect(find.text('Risultato finale più frequente'),findsOneWidget);
    final details = find.text('Dettagli della simulazione');
    await reveal(tester, details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Risultati esatti all’intervallo'));
    expect(find.text('Risultati esatti all’intervallo'),findsOneWidget);
    await reveal(tester, find.text('Gol per intervallo di 15 minuti'));
    expect(find.text('Gol per intervallo di 15 minuti'),findsOneWidget);
    final replay = find.text('Una partita simulata (esempio)');
    await reveal(tester, replay);
    await tester.tap(replay);
    await tester.pumpAndSettle();
    await reveal(tester, find.textContaining('Un solo scenario fra le 20.000 prove'));
    expect(tester.takeException(),isNull);
  });

  testWidgets('palinsesto Italia default can be broadened; stale result is cleared', (tester) async {
    size(tester);
    await tester.pumpWidget(MaterialApp(home:GoalVdLineDailySimulatorScreen(
      initialDate:now,service:service(), loadCalendar:(_) async =>
        [fixture(country:'Finland',league:'Domestic League')],
    )));
    await tester.tap(find.byKey(const Key('dailySimulatorStart')));
    await tester.pumpAndSettle();
    expect(find.text('0/5 partite simulate'),findsOneWidget);
    expect(find.textContaining('Nessuna partita non iniziata compatibile'),findsOneWidget);
    await reveal(tester, find.byKey(const Key('dailySimulatorSchedule')));
    await tester.tap(find.byKey(const Key('dailySimulatorSchedule')));
    await tester.pumpAndSettle();
    expect(find.text('0/5 partite simulate'),findsNothing);
    await reveal(tester, find.byKey(const Key('dailySimulatorStart')));
    await tester.tap(find.byKey(const Key('dailySimulatorStart')));
    await tester.pumpAndSettle();
    expect(find.text('1/5 partite simulate'),findsOneWidget);
  });

  testWidgets('shows the saved first simulation and real archive count', (tester) async {
    size(tester);
    final archive = DailySimulatorMemory(clock:()=>now);
    await tester.pumpWidget(MaterialApp(home:GoalVdLineDailySimulatorScreen(
      initialDate:now,service:service(memory:archive),
      loadCalendar:(_) async => [fixture()],
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dailySimulatorStart')));
    await tester.pumpAndSettle();
    await reveal(tester,find.text('Prima simulazione archiviata'));
    expect(find.text('Prima simulazione archiviata'),findsOneWidget);
    await reveal(tester,find.byKey(const Key('dailySimulatorArchiveCount')));
    expect(find.text('1 partita archiviata · 1 in attesa'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('shows progress and allows interruption before calendar completion', (tester) async {
    size(tester);
    final pending = Completer<List<MatchModel>>();
    await tester.pumpWidget(MaterialApp(home:GoalVdLineDailySimulatorScreen(
      initialDate:now,service:service(),loadCalendar:(_)=>pending.future,
    )));
    await tester.tap(find.byKey(const Key('dailySimulatorStart')));
    await tester.pump();
    expect(find.text('Caricamento del palinsesto…'),findsOneWidget);
    await tester.ensureVisible(find.text('Interrompi'));
    await tester.pump();
    expect(find.text('Interrompi').hitTestable(),findsOneWidget);
    await tester.tap(find.text('Interrompi'));
    await tester.pump();
    expect(find.text('Interruzione in corso…'),findsOneWidget);
    pending.complete([fixture()]);
    await tester.pumpAndSettle();
    expect(find.text('Simulazione interrotta.'),findsOneWidget);
    expect(find.textContaining('partite simulate'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
