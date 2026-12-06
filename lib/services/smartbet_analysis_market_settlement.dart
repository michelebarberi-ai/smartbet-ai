import 'goalvdline_extra_markets_service.dart';

enum SmartBetAnalysisSettlement { correct, wrong, unsupported }

class SmartBetAnalysisMarketSettlement {
  const SmartBetAnalysisMarketSettlement._();

  static SmartBetAnalysisSettlement evaluate({
    required String market,
    required int homeGoals,
    required int awayGoals,
  }) {
    if (homeGoals < 0 || awayGoals < 0) {
      return SmartBetAnalysisSettlement.unsupported;
    }

    final normalized = _normalize(market);
    // Period/extra markets use a dedicated verified-outcome evaluator.
    if (GoalVdLineExtraMarketsService.isExtraMarket(normalized)) {
      return SmartBetAnalysisSettlement.unsupported;
    }

    if (normalized.isEmpty ||
        normalized == 'N/D' ||
        normalized == 'COMBO CHANCE') {
      return SmartBetAnalysisSettlement.unsupported;
    }

    // B78: un mercato OPPURE è una DISGIUNZIONE, non la combo AND (+).
    // Separiamo solo la parola O isolata, quindi OVER non viene spezzato.
    // Entrambe le condizioni devono essere note e valutabili.
    // Se una è incompleta/sconosciuta, il mercato non viene classificato
    // neppure quando l'altra condizione risulterebbe vera.
    final orParts = normalized.split(RegExp(r'\s+O\s+'));
    if (orParts.length > 1) {
      if (orParts.length != 2 || orParts.any((part) => part.isEmpty)) {
        return SmartBetAnalysisSettlement.unsupported;
      }
      var hasUnsupported = false;
      var hasCorrect = false;
      for (final part in orParts) {
        final outcome = evaluate(
          market: _expandComboToken(part),
          homeGoals: homeGoals,
          awayGoals: awayGoals,
        );
        if (outcome == SmartBetAnalysisSettlement.correct) {
          hasCorrect = true;
        }
        if (outcome == SmartBetAnalysisSettlement.unsupported) {
          hasUnsupported = true;
        }
      }
      // Una condizione malformata non può rendere verificabile un mercato.
      if (hasUnsupported) return SmartBetAnalysisSettlement.unsupported;
      return hasCorrect
          ? SmartBetAnalysisSettlement.correct
          : SmartBetAnalysisSettlement.wrong;
    }

    // ============================================================
    // COMBO
    // Esempi:
    // 1X + O1.5
    // X2 + OVER 1.5
    //
    // Usiamo " + " come separatore per non spezzare CASA 2+ GOL.
    // ============================================================

    final comboParts = normalized.split(RegExp(r'\s+\+\s+'));

    if (comboParts.length > 1) {
      var hasUnsupported = false;
      var hasWrong = false;

      for (final rawPart in comboParts) {
        final part = _expandComboToken(rawPart);

        final result = evaluate(
          market: part,
          homeGoals: homeGoals,
          awayGoals: awayGoals,
        );

        if (result == SmartBetAnalysisSettlement.wrong) {
          hasWrong = true;
        }

        if (result == SmartBetAnalysisSettlement.unsupported) {
          hasUnsupported = true;
        }
      }

      return hasUnsupported
          ? SmartBetAnalysisSettlement.unsupported
          : hasWrong ? SmartBetAnalysisSettlement.wrong : SmartBetAnalysisSettlement.correct;
    }

    // Canonical saved exact score. No inference for a bare ambiguous score.
    final exact = RegExp(r'^RISULTATO ESATTO (\d{1,2})[-:]([0-9]{1,2})

    // ============================================================
    // 1X2
    // ============================================================

    switch (normalized) {
      case '1':
        return _result(homeGoals > awayGoals);

      case 'X':
        return _result(homeGoals == awayGoals);

      case '2':
        return _result(awayGoals > homeGoals);

      case '1X':
        return _result(homeGoals >= awayGoals);

      case 'X2':
      case '2X': // Alias colloquiale; la chiave bookmaker resta X2.
        return _result(awayGoals >= homeGoals);

      case '12':
        return _result(homeGoals != awayGoals);
    }

    // ============================================================
    // OVER / UNDER
    // ============================================================

    // HANDICAP EUROPEO 1X2.
    // Formato: HCP EURO CASA -1 X
    final europeanHandicap = RegExp(
      r'^HCP EURO CASA ([+-]?[0-9]+) ([1X2])$',
    ).firstMatch(normalized);

    if (europeanHandicap != null) {
      final adjustment = int.tryParse(europeanHandicap.group(1)!);
      final selection = europeanHandicap.group(2)!;

      if (adjustment == null || adjustment < -5 || adjustment > 5) {
        return SmartBetAnalysisSettlement.unsupported;
      }

      final adjustedDifference = homeGoals + adjustment - awayGoals;

      switch (selection) {
        case '1':
          return _result(adjustedDifference > 0);
        case 'X':
          return _result(adjustedDifference == 0);
        case '2':
          return _result(adjustedDifference < 0);
      }
    }

    final goalsLine = RegExp(
      r'^(OVER|UNDER)\s+(\d+(?:\.\d+)?)$',
    ).firstMatch(normalized);

    if (goalsLine != null) {
      final type = goalsLine.group(1)!;
      final line = double.tryParse(goalsLine.group(2)!);

      if (line == null) {
        return SmartBetAnalysisSettlement.unsupported;
      }

      if (type == 'OVER') {
        return _result(totalGoals > line);
      }

      return _result(totalGoals < line);
    }

    // ============================================================
    // GOAL / NO GOAL
    // ============================================================

    switch (normalized) {
      case 'GOAL':
        return _result(homeGoals > 0 && awayGoals > 0);

      case 'NO GOAL':
        return _result(homeGoals == 0 || awayGoals == 0);
    }

    // ============================================================
    // TEAM GOALS
    // ============================================================

    switch (normalized) {
      case 'CASA SEGNA':
        return _result(homeGoals >= 1);

      case 'OSPITE SEGNA':
        return _result(awayGoals >= 1);

      case 'CASA 2+ GOL':
      case 'CASA ALMENO 2 GOL':
        return _result(homeGoals >= 2);

      case 'OSPITE 2+ GOL':
      case 'OSPITE ALMENO 2 GOL':
        return _result(awayGoals >= 2);

      case 'CASA 3+ GOL':
      case 'CASA ALMENO 3 GOL':
        return _result(homeGoals >= 3);

      case 'OSPITE 3+ GOL':
      case 'OSPITE ALMENO 3 GOL':
        return _result(awayGoals >= 3);

      // Il risultato finale da solo non permette di sapere
      // quale squadra abbia segnato il primo gol.
      case 'CASA SEGNA PRIMA':
      case 'OSPITE SEGNA PRIMA':
        return SmartBetAnalysisSettlement.unsupported;
    }

    // ============================================================
    // MULTIGOL
    // ============================================================

    final multigol = RegExp(r'^MULTIGOL\s+(\d+)-(\d+)$').firstMatch(normalized);

    if (multigol != null) {
      final minimum = int.tryParse(multigol.group(1)!);
      final maximum = int.tryParse(multigol.group(2)!);

      if (minimum == null || maximum == null || minimum > maximum) {
        return SmartBetAnalysisSettlement.unsupported;
      }

      return _result(totalGoals >= minimum && totalGoals <= maximum);
    }

    return SmartBetAnalysisSettlement.unsupported;
  }

  static SmartBetAnalysisSettlement _result(bool correct) {
    return correct
        ? SmartBetAnalysisSettlement.correct
        : SmartBetAnalysisSettlement.wrong;
  }

  static String _expandComboToken(String value) {
    final token = _normalize(value);

    final shortOver = RegExp(r'^O(\d+(?:\.\d+)?)$').firstMatch(token);

    if (shortOver != null) {
      return 'OVER ${shortOver.group(1)}';
    }

    final shortUnder = RegExp(r'^U(\d+(?:\.\d+)?)$').firstMatch(token);

    if (shortUnder != null) {
      return 'UNDER ${shortUnder.group(1)}';
    }

    return token;
  }

  static String _normalize(String value) {
    return value.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  }
}
)
        .firstMatch(normalized);
    if (exact != null) {
      return _result(homeGoals == int.parse(exact.group(1)!) &&
          awayGoals == int.parse(exact.group(2)!));
    }

    final totalGoals = homeGoals + awayGoals;

    // ============================================================
    // 1X2
    // ============================================================

    switch (normalized) {
      case '1':
        return _result(homeGoals > awayGoals);

      case 'X':
        return _result(homeGoals == awayGoals);

      case '2':
        return _result(awayGoals > homeGoals);

      case '1X':
        return _result(homeGoals >= awayGoals);

      case 'X2':
      case '2X': // Alias colloquiale; la chiave bookmaker resta X2.
        return _result(awayGoals >= homeGoals);

      case '12':
        return _result(homeGoals != awayGoals);
    }

    // ============================================================
    // OVER / UNDER
    // ============================================================

    // HANDICAP EUROPEO 1X2.
    // Formato: HCP EURO CASA -1 X
    final europeanHandicap = RegExp(
      r'^HCP EURO CASA ([+-]?[0-9]+) ([1X2])$',
    ).firstMatch(normalized);

    if (europeanHandicap != null) {
      final adjustment = int.tryParse(europeanHandicap.group(1)!);
      final selection = europeanHandicap.group(2)!;

      if (adjustment == null || adjustment < -5 || adjustment > 5) {
        return SmartBetAnalysisSettlement.unsupported;
      }

      final adjustedDifference = homeGoals + adjustment - awayGoals;

      switch (selection) {
        case '1':
          return _result(adjustedDifference > 0);
        case 'X':
          return _result(adjustedDifference == 0);
        case '2':
          return _result(adjustedDifference < 0);
      }
    }

    final goalsLine = RegExp(
      r'^(OVER|UNDER)\s+(\d+(?:\.\d+)?)$',
    ).firstMatch(normalized);

    if (goalsLine != null) {
      final type = goalsLine.group(1)!;
      final line = double.tryParse(goalsLine.group(2)!);

      if (line == null) {
        return SmartBetAnalysisSettlement.unsupported;
      }

      if (type == 'OVER') {
        return _result(totalGoals > line);
      }

      return _result(totalGoals < line);
    }

    // ============================================================
    // GOAL / NO GOAL
    // ============================================================

    switch (normalized) {
      case 'GOAL':
        return _result(homeGoals > 0 && awayGoals > 0);

      case 'NO GOAL':
        return _result(homeGoals == 0 || awayGoals == 0);
    }

    // ============================================================
    // TEAM GOALS
    // ============================================================

    switch (normalized) {
      case 'CASA SEGNA':
        return _result(homeGoals >= 1);

      case 'OSPITE SEGNA':
        return _result(awayGoals >= 1);

      case 'CASA 2+ GOL':
      case 'CASA ALMENO 2 GOL':
        return _result(homeGoals >= 2);

      case 'OSPITE 2+ GOL':
      case 'OSPITE ALMENO 2 GOL':
        return _result(awayGoals >= 2);

      case 'CASA 3+ GOL':
      case 'CASA ALMENO 3 GOL':
        return _result(homeGoals >= 3);

      case 'OSPITE 3+ GOL':
      case 'OSPITE ALMENO 3 GOL':
        return _result(awayGoals >= 3);

      // Il risultato finale da solo non permette di sapere
      // quale squadra abbia segnato il primo gol.
      case 'CASA SEGNA PRIMA':
      case 'OSPITE SEGNA PRIMA':
        return SmartBetAnalysisSettlement.unsupported;
    }

    // ============================================================
    // MULTIGOL
    // ============================================================

    final multigol = RegExp(r'^MULTIGOL\s+(\d+)-(\d+)$').firstMatch(normalized);

    if (multigol != null) {
      final minimum = int.tryParse(multigol.group(1)!);
      final maximum = int.tryParse(multigol.group(2)!);

      if (minimum == null || maximum == null || minimum > maximum) {
        return SmartBetAnalysisSettlement.unsupported;
      }

      return _result(totalGoals >= minimum && totalGoals <= maximum);
    }

    return SmartBetAnalysisSettlement.unsupported;
  }

  static SmartBetAnalysisSettlement _result(bool correct) {
    return correct
        ? SmartBetAnalysisSettlement.correct
        : SmartBetAnalysisSettlement.wrong;
  }

  static String _expandComboToken(String value) {
    final token = _normalize(value);

    final shortOver = RegExp(r'^O(\d+(?:\.\d+)?)$').firstMatch(token);

    if (shortOver != null) {
      return 'OVER ${shortOver.group(1)}';
    }

    final shortUnder = RegExp(r'^U(\d+(?:\.\d+)?)$').firstMatch(token);

    if (shortUnder != null) {
      return 'UNDER ${shortUnder.group(1)}';
    }

    return token;
  }

  static String _normalize(String value) {
    return value.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  }
}
