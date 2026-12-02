import 'package:flutter_test/flutter_test.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_market_groups.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_markets_service.dart';
import 'package:smartbet_ai_new/services/goalvdline_extra_goal_catalog.dart';

void main() {
  test('B83 subgroups exactly partition visible possible canonical markets', () {
    for (final family in [
      GoalVdLineExtraMarketFamily.multigolSpecial,
      GoalVdLineExtraMarketFamily.comboTempi,
      GoalVdLineExtraMarketFamily.specialGoals,
    ]) {
      final groups = GoalVdLineExtraMarketGroups.groups(family);
      final all = GoalVdLineExtraMarketGroups.marketsFor(family);
      final combined = groups.expand((g) => g.markets).toList();
      expect(combined.toSet(), all.toSet());
      expect(combined.length, all.length);
      expect(groups.every((g) => g.markets.isNotEmpty), isTrue);
      for (final g in groups) {
        expect(GoalVdLineExtraMarketGroups.marketsFor(family, groupId: g.id), g.markets);
      }
      expect(GoalVdLineExtraMarketGroups.marketsFor(family, groupId: 'invalid'), isEmpty);
    }
    expect(GoalVdLineExtraMarketGroups.marketsFor(GoalVdLineExtraMarketFamily.totalCorners), isEmpty);
  });

  test('B83 only mathematically impossible under combinations hidden', () {
    final hidden = GoalVdLineExtraGoalCatalog.comboTempi
        .where((m) => !GoalVdLineExtraMarketGroups.isPossible(m)).toSet();
    expect(hidden, {
      'HTFT 1/X U1.5', 'HTFT 2/X U1.5',
      'HTFT 1/2 U1.5', 'HTFT 2/1 U1.5',
      'HTFT 1/2 U2.5', 'HTFT 2/1 U2.5',
    });
    expect(GoalVdLineExtraMarketGroups.isPossible('HTFT 1/X U2.5'), isTrue);
    expect(GoalVdLineExtraGoalCatalog.comboTempi.length, 63);
    expect(GoalVdLineExtraMarketGroups.displayName('HTFT 1/1 O1.5'), 'Parziale/Finale 1/1 + Over 1.5');
  });
}
