import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/models/match_model.dart';
import 'package:smartbet_ai_new/widgets/player_fixture_picker.dart';

MatchModel _game(
  int id,
  String country,
  int leagueId,
  String league,
  String home,
  String away,
  String date,
) => MatchModel.fromApi({
  'fixture': {
    'id': id,
    'date': date,
    'status': {'short': 'NS'},
  },
  'league': {'id': leagueId, 'name': league, 'country': country, 'season': 2026},
  'teams': {
    'home': {'id': id * 2, 'name': home},
    'away': {'id': id * 2 + 1, 'name': away},
  },
});

const _cup = 'Copa del Rey';
const _conference = 'UEFA Europa Conference League';

List<MatchModel> _schedule() => [
  _game(1, 'Spagna', 143, _cup, 'Cadiz', 'Sporting Gijon', '2026-12-18T18:00Z'),
  _game(2, 'Europa', 848, _conference, 'Ajax', 'Getafe', '2026-12-17T20:00Z'),
  _game(3, 'Spain', 143, _cup, 'FC Andorra', 'Tenerife', '2026-12-17T19:00Z'),
];

Future<void> _open(
  WidgetTester tester,
  List<MatchModel> matches, {
  ValueChanged<MatchModel?>? onSelected,
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData.dark(),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async {
              final chosen = await showPlayerFixturePicker(context, matches);
              onSelected?.call(chosen);
            },
            child: const Text('Apri'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Apri'));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('one heading per league, sorted fixtures and original selection', (
    tester,
  ) async {
    final games = _schedule();
    MatchModel? selected;
    await _open(tester, games, onSelected: (m) => selected = m);
    expect(find.text(_cup), findsOneWidget);
    expect(find.text(_conference), findsOneWidget);
    expect(find.textContaining('SPAGNA · 2 partite'), findsOneWidget);
    expect(find.textContaining('EUROPA · 1 partita'), findsOneWidget);
    expect(find.text('Ajax – Getafe'), findsNothing);
    expect(find.text('FC Andorra – Tenerife'), findsNothing);

    await tester.tap(find.text(_cup));
    await tester.pumpAndSettle();
    final earlier = find.text('FC Andorra – Tenerife');
    final later = find.text('Cadiz – Sporting Gijon');
    expect(tester.getTopLeft(earlier).dy, lessThan(tester.getTopLeft(later).dy));
    expect(find.text('Ajax – Getafe'), findsNothing);
    expect(games.map((m) => m.fixtureId), [1, 2, 3]);
    await tester.tap(earlier);
    await tester.pumpAndSettle();
    expect(selected, same(games[2]));
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('filter opens matching groups and clearing restores browsing', (
    tester,
  ) async {
    await _open(tester, _schedule());
    await tester.tap(find.text(_conference));
    await tester.pumpAndSettle();
    await _search(tester, '  tEnEriFE  ');
    expect(find.text('FC Andorra – Tenerife'), findsOneWidget);
    expect(find.text('Cadiz – Sporting Gijon'), findsNothing);
    expect(find.textContaining('SPAGNA · 1 partita'), findsOneWidget);
    expect(find.text(_conference), findsNothing);
    await _search(tester, 'copa del rey');
    expect(find.text('Cadiz – Sporting Gijon'), findsOneWidget);
    expect(find.text('FC Andorra – Tenerife'), findsOneWidget);
    await _search(tester, 'Spagna');
    expect(find.textContaining('SPAGNA · 2 partite'), findsOneWidget);
    await _search(tester, 'inesistente');
    expect(find.text('Nessuna partita trovata'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancella ricerca'));
    await tester.pumpAndSettle();
    expect(find.text(_cup), findsOneWidget);
    expect(find.text('Ajax – Getafe'), findsOneWidget);
    expect(find.text('FC Andorra – Tenerife'), findsNothing);
  });

  testWidgets('same league name in two countries stays separate', (tester) async {
    await _open(tester, [
      _game(4, 'Brazil', 71, 'Serie A', 'Santos', 'Flamengo', '2026-12-18T15:00Z'),
      _game(5, 'Italy', 135, 'Serie A', 'Roma', 'Milan', '2026-12-18T14:00Z'),
    ]);
    await _search(tester, 'serie a');
    expect(find.text('Serie A'), findsNWidgets(2));
    expect(find.textContaining('ITALIA · 1 partita'), findsOneWidget);
    expect(find.textContaining('BRASILE · 1 partita'), findsOneWidget);
    await _search(tester, 'Italia');
    expect(find.text('Roma – Milan'), findsOneWidget);
    expect(find.text('Santos – Flamengo'), findsNothing);
  });

  testWidgets('compact screen with keyboard and a long league name', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final games = _schedule();
    MatchModel? selected;
    await _open(tester, games, onSelected: (m) => selected = m);
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    await _search(tester, 'Ajax');
    expect(find.text(_conference), findsOneWidget);
    final result = find.text('Ajax – Getafe');
    await tester.ensureVisible(result);
    await tester.pumpAndSettle();
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(selected, same(games[1]));
    expect(tester.takeException(), isNull);
  });
}
