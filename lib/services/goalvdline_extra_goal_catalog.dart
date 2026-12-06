import 'dart:math' as math;

/// B82: canonical IDs for observation-only goal markets. These are sporting
/// event definitions, not proof of bookmaker availability or calibration.
class GoalVdLineExtraGoalCatalog {
  const GoalVdLineExtraGoalCatalog._();

  static const multigol = <String>[
    'MULTIGOL 1T 1-2',
    'MULTIGOL 1T 1-3',
    'MULTIGOL 1T 1-4',
    'MULTIGOL 1T 2-3',
    'MULTIGOL 1T 2-4',
    'MULTIGOL 1T 3-4',
    'MULTIGOL 2T 1-2',
    'MULTIGOL 2T 1-3',
    'MULTIGOL 2T 1-4',
    'MULTIGOL 2T 2-3',
    'MULTIGOL 2T 2-4',
    'MULTIGOL 2T 3-4',
    'MULTIGOL CASA 1-2',
    'MULTIGOL CASA 1-3',
    'MULTIGOL CASA 1-4',
    'MULTIGOL CASA 2-3',
    'MULTIGOL CASA 2-4',
    'MULTIGOL CASA 3-4',
    'MULTIGOL OSPITE 1-2',
    'MULTIGOL OSPITE 1-3',
    'MULTIGOL OSPITE 1-4',
    'MULTIGOL OSPITE 2-3',
    'MULTIGOL OSPITE 2-4',
    'MULTIGOL OSPITE 3-4',
  ];
  static const comboTempi = <String>[
    'HTFT 1/1',
    'HTFT 1/X',
    'HTFT 1/2',
    'HTFT X/1',
    'HTFT X/X',
    'HTFT X/2',
    'HTFT 2/1',
    'HTFT 2/X',
    'HTFT 2/2',
    'HTFT 1X/1X',
    'HTFT 1X/X2',
    'HTFT 1X/12',
    'HTFT X2/1X',
    'HTFT X2/X2',
    'HTFT X2/12',
    'HTFT 12/1X',
    'HTFT 12/X2',
    'HTFT 12/12',
    'HTFT 1X/1',
    'HTFT 1X/X',
    'HTFT 1X/2',
    'HTFT X2/1',
    'HTFT X2/X',
    'HTFT X2/2',
    'HTFT 12/1',
    'HTFT 12/X',
    'HTFT 12/2',
    'HTFT 1/1 O1.5',
    'HTFT 1/1 U1.5',
    'HTFT 1/1 O2.5',
    'HTFT 1/1 U2.5',
    'HTFT 1/X O1.5',
    'HTFT 1/X U1.5',
    'HTFT 1/X O2.5',
    'HTFT 1/X U2.5',
    'HTFT 1/2 O1.5',
    'HTFT 1/2 U1.5',
    'HTFT 1/2 O2.5',
    'HTFT 1/2 U2.5',
    'HTFT X/1 O1.5',
    'HTFT X/1 U1.5',
    'HTFT X/1 O2.5',
    'HTFT X/1 U2.5',
    'HTFT X/X O1.5',
    'HTFT X/X U1.5',
    'HTFT X/X O2.5',
    'HTFT X/X U2.5',
    'HTFT X/2 O1.5',
    'HTFT X/2 U1.5',
    'HTFT X/2 O2.5',
    'HTFT X/2 U2.5',
    'HTFT 2/1 O1.5',
    'HTFT 2/1 U1.5',
    'HTFT 2/1 O2.5',
    'HTFT 2/1 U2.5',
    'HTFT 2/X O1.5',
    'HTFT 2/X U1.5',
    'HTFT 2/X O2.5',
    'HTFT 2/X U2.5',
    'HTFT 2/2 O1.5',
    'HTFT 2/2 U1.5',
    'HTFT 2/2 O2.5',
    'HTFT 2/2 U2.5',
  ];
  static const specialGoals = <String>[
    'PRIMO GOL FT CASA',
    'PRIMO GOL FT OSPITE',
    'PRIMO GOL FT NESSUNO',
    'PRIMO GOL 1T CASA',
    'PRIMO GOL 1T OSPITE',
    'PRIMO GOL 1T NESSUNO',
    'PRIMO GOL 2T CASA',
    'PRIMO GOL 2T OSPITE',
    'PRIMO GOL 2T NESSUNO',
    'RETE INVIOLATA CASA SI',
    'RETE INVIOLATA CASA NO',
    'RETE INVIOLATA OSPITE SI',
    'RETE INVIOLATA OSPITE NO',
    'MINUTO PRIMO GOL PARTITA 0-15',
    'MINUTO PRIMO GOL PARTITA 16-30',
    'MINUTO PRIMO GOL PARTITA 31-HT',
    'MINUTO PRIMO GOL PARTITA 46-60',
    'MINUTO PRIMO GOL PARTITA 61-75',
    'MINUTO PRIMO GOL PARTITA 76-FT',
    'MINUTO PRIMO GOL PARTITA NESSUNO',
    'MINUTO PRIMO GOL CASA 0-15',
    'MINUTO PRIMO GOL CASA 16-30',
    'MINUTO PRIMO GOL CASA 31-HT',
    'MINUTO PRIMO GOL CASA 46-60',
    'MINUTO PRIMO GOL CASA 61-75',
    'MINUTO PRIMO GOL CASA 76-FT',
    'MINUTO PRIMO GOL CASA NESSUNO',
    'MINUTO PRIMO GOL OSPITE 0-15',
    'MINUTO PRIMO GOL OSPITE 16-30',
    'MINUTO PRIMO GOL OSPITE 31-HT',
    'MINUTO PRIMO GOL OSPITE 46-60',
    'MINUTO PRIMO GOL OSPITE 61-75',
    'MINUTO PRIMO GOL OSPITE 76-FT',
    'MINUTO PRIMO GOL OSPITE NESSUNO',
  ];

  static const _outcomes = ['1', 'X', '2'];

  static String _result(int home, int away) =>
      home > away ? '1' : home == away ? 'X' : '2';

  static bool _valid(int? v) => v != null && v >= 0 && v <= 100;

  /// Score-derived markets only. Timing/first-goal markets require a separate
  /// verified event timeline, not a reconstruction from the score.
  static bool? scoreHit(String market, {
    int? homeHt, int? awayHt, int? homeFt, int? awayFt,
  }) {
    if (market.startsWith('RETE INVIOLATA ')) {
      if (!specialGoals.contains(market) ||
          !_valid(homeFt) || !_valid(awayFt)) return null;
      final parts = market.split(' ');
      final conceded = parts[2] == 'CASA' ? awayFt! : homeFt!;
      return (conceded == 0) == (parts[3] == 'SI');
    }
    // Team multigol is a regulation FT event; halftime is irrelevant.
    if (multigol.contains(market) &&
        (market.startsWith('MULTIGOL CASA ') || market.startsWith('MULTIGOL OSPITE '))) {
      if (!_valid(homeFt) || !_valid(awayFt)) return null;
      final parts=market.split(' ');
      final bounds=parts.last.split('-').map(int.parse).toList();
      final goals=parts[1]=='CASA'?homeFt!:awayFt!;
      return goals>=bounds[0] && goals<=bounds[1];
    }
    if (!_valid(homeHt) || !_valid(awayHt) ||
        !_valid(homeFt) || !_valid(awayFt) ||
        homeFt! < homeHt! || awayFt! < awayHt!) return null;
    final h = homeHt, a = awayHt, f = homeFt, g = awayFt;
    if (multigol.contains(market)) {
      final parts = market.split(' ');
      final bounds = parts.last.split('-').map(int.parse).toList();
      final total = switch (parts[1]) {
        '1T' => h + a,
        '2T' => f + g - h - a,
        'CASA' => f,
        'OSPITE' => g,
        _ => -1,
      };
      return total >= bounds[0] && total <= bounds[1];
    }
    if (comboTempi.contains(market)) {
      final parts = market.split(' ');
      final pair = parts[1].split('/');
      final matches = pair[0].contains(_result(h, a)) &&
          pair[1].contains(_result(f, g));
      if (parts.length == 2) return matches;
      final threshold = double.parse(parts[2].substring(1));
      return matches && (parts[2].startsWith('O')
          ? f + g > threshold : f + g < threshold);
    }
    return null;
  }

  /// Truncated and normalized Poisson scenario, with the same explicit
  /// 45/55 split as B81. Joint HT/FT probabilities respect dependence:
  /// FT = HT + second half. No multiplication of marginal HT and FT picks.
  static List<double> _poisson(double lambda) {
    final p = List<double>.filled(37, 0);
    p[0] = math.exp(-lambda);
    for (var i = 1; i < p.length; i++) {
      p[i] = p[i - 1] * lambda / i;
    }
    final total = p.fold<double>(0, (a, b) => a + b);
    return p.map((v) => v / total).toList(growable: false);
  }

  static double _interval(double lambda, String range) {
    final bounds = range.split('-').map(int.parse).toList();
    return _poisson(lambda)
        .sublist(bounds[0], bounds[1] + 1)
        .fold<double>(0, (a, b) => a + b);
  }

  static Map<String, double?> scenarios({
    required double home,
    required double away,
    required List<String> markets,
    double homeFirstHalfShare = 0.45,
    double? awayFirstHalfShare,
  }) {
    final output = <String, double?>{for (final m in markets) m: null};
    final awayShare = awayFirstHalfShare ?? homeFirstHalfShare;
    if (!home.isFinite || !away.isFinite || home <= 0 ||
        away <= 0 || home > 12 || away > 12 ||
        !homeFirstHalfShare.isFinite || homeFirstHalfShare <= 0 ||
        homeFirstHalfShare >= 1 || !awayShare.isFinite ||
        awayShare <= 0 || awayShare >= 1) return output;
    for (final m in markets) {
      final p = m.split(' ');
      if (multigol.contains(m)) {
        final lambda = switch (p[1]) {
          '1T' => home * homeFirstHalfShare + away * awayShare,
          '2T' => home * (1 - homeFirstHalfShare) + away * (1 - awayShare),
          'CASA' => home,
          _ => away,
        };
        output[m] = _interval(lambda, p.last) * 100;
      } else if (specialGoals.contains(m) && m.startsWith('RETE INVIOLATA ')) {
        final zero = math.exp(-(p[2] == 'CASA' ? away : home));
        output[m] = (p[3] == 'SI' ? zero : 1 - zero) * 100;
      }
    }
    if (!markets.any(comboTempi.contains)) return output;
    final h1 = _poisson(home * homeFirstHalfShare), a1 = _poisson(away * awayShare);
    final h2 = _poisson(home * (1-homeFirstHalfShare)), a2 = _poisson(away * (1-awayShare));
    // Bin by actual HT/FT outcome and FT goals (0, 1, 2, >=3).
    final joint = List.generate(3, (_) =>
        List.generate(3, (_) => List<double>.filled(4, 0)));
    var mass = 0.0;
    for (var h = 0; h < h1.length; h++) {
      for (var a = 0; a < a1.length; a++) {
        final p1 = h1[h] * a1[a];
        if (p1 < 1e-14) continue;
        final ht = _outcomes.indexOf(_result(h, a));
        for (var i = 0; i < h2.length; i++) {
          for (var j = 0; j < a2.length; j++) {
            final weight = p1 * h2[i] * a2[j];
            if (weight < 1e-16) continue;
            final ft = _outcomes.indexOf(_result(h + i, a + j));
            final total = math.min(3, h + a + i + j);
            joint[ht][ft][total] += weight;
            mass += weight;
          }
        }
      }
    }
    if (mass <= 0 || !mass.isFinite) return output;
    for (final market in markets.where(comboTempi.contains)) {
      final parts = market.split(' ');
      final pair = parts[1].split('/');
      var probability = 0.0;
      for (var h = 0; h < 3; h++) {
        if (!pair[0].contains(_outcomes[h])) continue;
        for (var f = 0; f < 3; f++) {
          if (!pair[1].contains(_outcomes[f])) continue;
          for (var total = 0; total < 4; total++) {
            if (parts.length == 3) {
              final line = double.parse(parts[2].substring(1));
              final hit = parts[2].startsWith('O')
                  ? total > line : total < line;
              if (!hit) continue;
            }
            probability += joint[h][f][total];
          }
        }
      }
      output[market] = (probability / mass * 100)
          .clamp(0.0, 100.0).toDouble();
    }
    return output;
  }
}
