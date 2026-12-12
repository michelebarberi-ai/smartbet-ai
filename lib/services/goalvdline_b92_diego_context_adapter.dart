import '../ai/diego_context_candidate.dart';

/// Describes provider-reported facts as observed by this device, not verified
/// medical diagnoses, final lineups, or the provider's original publish time.
class B92DiegoContextAdapter {
  const B92DiegoContextAdapter();

  List<DiegoContextEvidence> summarize({
    required int fixtureId, required int homeId, required int awayId,
    required DateTime kickoff, required DateTime observedAt,
    required DiegoContextKind kind, required Iterable<dynamic> rows,
  }) {
    if (fixtureId <= 0 || homeId <= 0 || awayId <= 0 || homeId == awayId ||
        !observedAt.isBefore(kickoff) ||
        (kind != DiegoContextKind.availability && kind != DiegoContextKind.lineup)) {
      return const [];
    }
    final reports = <int,Set<int>>{};
    final formations = <int,Set<String>>{};
    for (final row in rows) {
      if (row is! Map || row['team'] is! Map) continue;
      final team = (row['team'] as Map)['id'];
      if (team is! int || (team != homeId && team != awayId)) continue;
      if (kind == DiegoContextKind.availability) {
        final fixture = row['fixture'], player = row['player'];
        if (fixture is! Map || fixture['id'] != fixtureId || player is! Map ||
            player['id'] is! int || (player['id'] as int) <= 0) continue;
        (reports[team] ??= <int>{}).add(player['id'] as int);
      } else {
        // The lineups endpoint is explicitly requested for this fixture.
        // If a row carries an identity too, it must agree.
        final fixture = row['fixture'];
        if (fixture != null && (fixture is! Map || fixture['id'] != fixtureId)) continue;
        final xi = row['startXI'];
        if (xi is! List) continue;
        final players = <int>{};
        for (final entry in xi) {
          if (entry is! Map || entry['player'] is! Map) continue;
          final id = (entry['player'] as Map)['id'];
          if (id is int && id > 0) players.add(id);
        }
        final formation = row['formation'];
        if (players.length != 11 || formation is! String ||
            !RegExp(r'^\d(-\d){2,4}$').hasMatch(formation)) continue;
        final signature = (players.toList()..sort()).join(',') + '|$formation';
        (formations[team] ??= <String>{}).add(signature);
      }
    }
    return [
      for (final e in reports.entries)
        DiegoContextEvidence(fixtureId: fixtureId, teamId: e.key,
          kind: kind, status: DiegoEvidenceStatus.documented,
          source: 'API-Football /injuries; osservazione locale',
          statement: '${e.value.length} giocatori segnalati dal provider; '
            'disponibilità effettiva non confermata.',
          publishedAt: observedAt, observedAt: observedAt),
      for (final e in formations.entries)
        if (e.value.length == 1)
        for (final signature in e.value)
          DiegoContextEvidence(fixtureId: fixtureId, teamId: e.key,
            kind: kind, status: DiegoEvidenceStatus.documented,
            source: 'API-Football /fixtures/lineups; osservazione locale',
            statement: 'XI di 11 giocatori riportato; modulo ${signature.split('|').last}. '
              'Non certificato come formazione definitiva.',
            publishedAt: observedAt, observedAt: observedAt),
    ];
  }
}
