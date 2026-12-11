class TeamFormData {
  final int teamId;
  final String teamName;

  final int matchesPlayed;
  final int wins;
  final int draws;
  final int losses;

  final int goalsFor;
  final int goalsAgainst;

  final int homeWins;
  final int homeDraws;
  final int homeLosses;

  final int awayWins;
  final int awayDraws;
  final int awayLosses;

  final List<String> recentResults;

  const TeamFormData({
    required this.teamId,
    required this.teamName,
    required this.matchesPlayed,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.homeWins,
    required this.homeDraws,
    required this.homeLosses,
    required this.awayWins,
    required this.awayDraws,
    required this.awayLosses,
    required this.recentResults,
  });

  double get winRate {
    if (matchesPlayed == 0) {
      return 0;
    }

    return wins / matchesPlayed;
  }

  double get drawRate {
    if (matchesPlayed == 0) {
      return 0;
    }

    return draws / matchesPlayed;
  }

  double get lossRate {
    if (matchesPlayed == 0) {
      return 0;
    }

    return losses / matchesPlayed;
  }

  double get goalsPerMatch {
    if (matchesPlayed == 0) {
      return 0;
    }

    return goalsFor / matchesPlayed;
  }

  double get concededPerMatch {
    if (matchesPlayed == 0) {
      return 0;
    }

    return goalsAgainst / matchesPlayed;
  }

  double get goalDifference {
    return (goalsFor - goalsAgainst).toDouble();
  }

  double get formPoints {
    if (matchesPlayed == 0) {
      return 0;
    }

    return ((wins * 3) + draws) / (matchesPlayed * 3);
  }

  int get formScore {
    return (formPoints * 100).round().clamp(0, 100);
  }

  int get attackScore {
    if (matchesPlayed == 0) {
      return 0;
    }

    final score = (goalsPerMatch / 3) * 100;

    return score.round().clamp(0, 100);
  }

  int get defenseScore {
    if (matchesPlayed == 0) {
      return 0;
    }

    final score = 100 - ((concededPerMatch / 3) * 100);

    return score.round().clamp(0, 100);
  }

  int get homePerformance {
    final total = homeWins + homeDraws + homeLosses;

    if (total == 0) {
      return 50;
    }

    final points = (homeWins * 3) + homeDraws;

    return ((points / (total * 3)) * 100).round().clamp(0, 100);
  }

  int get awayPerformance {
    final total = awayWins + awayDraws + awayLosses;

    if (total == 0) {
      return 50;
    }

    final points = (awayWins * 3) + awayDraws;

    return ((points / (total * 3)) * 100).round().clamp(0, 100);
  }
}
