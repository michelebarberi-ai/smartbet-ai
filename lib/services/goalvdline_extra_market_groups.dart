import 'goalvdline_extra_goal_catalog.dart';
import 'goalvdline_extra_markets_service.dart';

class GoalVdLineExtraMarketGroup {
  final String id;
  final String title;
  final List<String> markets;
  const GoalVdLineExtraMarketGroup(this.id, this.title, this.markets);
}

/// Presentation and selection only: never changes persisted market IDs,
/// mathematical models, official coupon construction or settlement.
class GoalVdLineExtraMarketGroups {
  const GoalVdLineExtraMarketGroups._();

  static bool isPossible(String market) {
    if (!GoalVdLineExtraGoalCatalog.comboTempi.contains(market)) return true;
    final parts = market.split(' ');
    if (parts.length != 3 || !parts[2].startsWith('U')) return true;
    final maximum = double.parse(parts[2].substring(1)).floor();
    // An Under 1.5 or 2.5 admits only scores up to 1 or 2 total goals.
    // Exhaustive regulation score enumeration proves impossibility.
    for (var h = 0; h <= maximum; h++) {
      for (var a = 0; a <= maximum - h; a++) {
        for (var htH = 0; htH <= h; htH++) {
          for (var htA = 0; htA <= a; htA++) {
            if (GoalVdLineExtraGoalCatalog.scoreHit(market,
                homeHt: htH, awayHt: htA, homeFt: h, awayFt: a) == true) {
              return true;
            }
          }
        }
      }
    }
    return false;
  }

  static List<GoalVdLineExtraMarketGroup> groups(GoalVdLineExtraMarketFamily family) {
    final markets = GoalVdLineExtraMarketsService.marketFamilies[family]!;
    GoalVdLineExtraMarketGroup prefix(String id, String title, String start) =>
        GoalVdLineExtraMarketGroup(id, title,
          markets.where((m) => m.startsWith(start) && isPossible(m)).toList());
    switch (family) {
      case GoalVdLineExtraMarketFamily.multigolSpecial:
        return [
          prefix('multi-1t', 'Multigol 1° tempo', 'MULTIGOL 1T '),
          prefix('multi-2t', 'Multigol 2° tempo', 'MULTIGOL 2T '),
          prefix('multi-home', 'Multigol casa', 'MULTIGOL CASA '),
          prefix('multi-away', 'Multigol ospite', 'MULTIGOL OSPITE '),
        ];
      case GoalVdLineExtraMarketFamily.comboTempi:
        GoalVdLineExtraMarketGroup pair(String id, String title, int h, int f) =>
            GoalVdLineExtraMarketGroup(id, title, markets.where((m) {
              final parts = m.split(' ');
              if (parts.length != 2) return false;
              final sides = parts[1].split('/');
              return sides[0].length == h && sides[1].length == f;
            }).toList());
        return [
          pair('htft', 'Parziale / Finale', 1, 1),
          pair('dc-dc', 'Doppia Chance 1T / Doppia Chance finale', 2, 2),
          pair('dc-1x2', 'Doppia Chance 1T / 1X2 finale', 2, 1),
          for (final line in ['O1.5', 'U1.5', 'O2.5', 'U2.5'])
            GoalVdLineExtraMarketGroup('htft-$line',
              'Parziale / Finale + ${line.startsWith('O') ? 'Over' : 'Under'} ${line.substring(1)}',
              markets.where((m) => m.endsWith(' $line') && isPossible(m)).toList()),
        ];
      case GoalVdLineExtraMarketFamily.specialGoals:
        return [
          prefix('first-ft', 'Primo gol partita', 'PRIMO GOL FT '),
          prefix('first-1t', 'Primo gol 1° tempo', 'PRIMO GOL 1T '),
          prefix('first-2t', 'Primo gol 2° tempo', 'PRIMO GOL 2T '),
          prefix('clean-home', 'Rete inviolata casa', 'RETE INVIOLATA CASA '),
          prefix('clean-away', 'Rete inviolata ospite', 'RETE INVIOLATA OSPITE '),
          prefix('minute-ft', 'Minuto primo gol partita', 'MINUTO PRIMO GOL PARTITA '),
          prefix('minute-home', 'Minuto primo gol casa', 'MINUTO PRIMO GOL CASA '),
          prefix('minute-away', 'Minuto primo gol ospite', 'MINUTO PRIMO GOL OSPITE '),
        ];
      default:
        return const [];
    }
  }

  static List<String> marketsFor(GoalVdLineExtraMarketFamily family, {String? groupId}) {
    if (!GoalVdLineExtraMarketsService.visibleFamilies.contains(family)) return const [];
    if (groupId == null) {
      return GoalVdLineExtraMarketsService.marketFamilies[family]!
          .where(isPossible).toList();
    }
    for (final group in groups(family)) {
      if (group.id == groupId) return List.unmodifiable(group.markets);
    }
    return const [];
  }

  static String displayName(String market) {
    if (market.startsWith('HTFT ')) {
      final parts = market.split(' ');
      if (parts.length == 2) return 'Parziale/Finale ${parts[1]}';
      if (parts.length == 3) {
        final line = parts[2];
        return 'Parziale/Finale ${parts[1]} + ${line.startsWith('O') ? 'Over' : 'Under'} ${line.substring(1)}';
      }
    }
    if (market.startsWith('MULTIGOL ')) {
      final parts = market.split(' ');
      final scope = switch (parts[1]) {
        '1T' => '1° tempo', '2T' => '2° tempo',
        'CASA' => 'casa', 'OSPITE' => 'ospite', _ => parts[1],
      };
      return 'Multigol $scope ${parts[2]}';
    }
    if (market.startsWith('PRIMO GOL ') || market.startsWith('MINUTO PRIMO GOL ') ||
        market.startsWith('RETE INVIOLATA ')) {
      final label = market.toLowerCase()
          .replaceAll(' ft ', ' partita ')
          .replaceAll(' 1t ', ' 1° tempo ')
          .replaceAll(' 2t ', ' 2° tempo ')
          .replaceAll('31-ht', '31-fine 1T')
          .replaceAll('76-ft', '76-fine partita')
          .replaceAll(' si', ' sì');
      return label[0].toUpperCase() + label.substring(1);
    }
    return market;
  }
}
