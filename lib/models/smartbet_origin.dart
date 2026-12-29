/// Provenance of the 1X2 vector. The goal markets still use SmartCore.
enum SmartBetSource { unknown, local, advanced, fallback, unavailable }

enum SmartBetIssue {
  missingTeams('Identificativi delle squadre assenti'),
  localData('Dati locali insufficienti'),
  missingDossier('Dati insufficienti per il dossier'),
  dossierError('Errore nella preparazione del dossier'),
  billing('Limite di utilizzo o fatturazione del fornitore'),
  busy('Servizio occupato per limite temporaneo delle richieste'),
  access('Accesso al servizio negato'),
  provider('Fornitore IA indisponibile'),
  unavailable('Servizio temporaneamente indisponibile'),
  timeout('Tempo di attesa esaurito'),
  network('Connessione al servizio interrotta'),
  invalidResponse('Risposta IA incompleta o non valida'),
  rejected('Richiesta rifiutata dal servizio'),
  processing('Errore di elaborazione nell’app');

  const SmartBetIssue(this.label);
  final String label;

  static SmartBetIssue backend(int status, String code, String message) {
    final text = '$code $message'.toLowerCase().replaceAll('_', ' ');
    if ([
      'billing',
      'insufficient quota',
      'spend limit',
      'usage limit',
      'no credits remaining',
      'credit balance',
    ].any(text.contains)) {
      return billing;
    }
    if (status == 429 ||
        text.contains('rate limit') ||
        text.contains('occupato')) {
      return busy;
    }
    if (status == 401 || status == 403) return access;
    if (text.contains('ai provider unavailable')) return provider;
    if (status == 408 || status == 504) return timeout;
    if (status >= 500 ||
        text.contains('ai unavailable') ||
        text.contains('temporaneamente non disponibile')) {
      return unavailable;
    }
    return rejected;
  }
}

/// Only bounded numeric fields and enumerations are stored. No server text.
/// A prepared dossier is not evidence that the final model used it.
class SmartBetOrigin {
  const SmartBetOrigin(
    this.source, {
    this.issue,
    this.paused = false,
    this.cached = false,
    this.homeGames,
    this.awayGames,
    this.dossierQuality,
  });
  static const unknown = SmartBetOrigin(SmartBetSource.unknown);
  final SmartBetSource source;
  final SmartBetIssue? issue;
  final bool paused, cached;
  final int? homeGames, awayGames, dossierQuality;

  SmartBetOrigin completed(
    SmartBetSource next, {
    SmartBetIssue? issue,
    int? dossier,
    bool paused = false,
  }) => SmartBetOrigin(
    next,
    issue: issue,
    paused: paused,
    homeGames: homeGames,
    awayGames: awayGames,
    dossierQuality: dossier,
  );

  String get description {
    final label = switch (source) {
      SmartBetSource.advanced => 'Analisi avanzata',
      SmartBetSource.local => 'Calcolo locale diretto',
      SmartBetSource.fallback => 'Calcolo locale sostitutivo',
      SmartBetSource.unavailable => 'Analisi non disponibile',
      SmartBetSource.unknown => 'Origine non registrata',
    };
    return [
      label,
      if (cached) 'da memoria',
      if (paused) 'richieste in pausa',
      if (issue != null) issue!.label,
    ].join(' · ');
  }

  String get dataDescription => [
    if (homeGames != null && awayGames != null)
      'Forma recente su $homeGames gare per la squadra di casa e $awayGames per l’ospite',
    if (dossierQuality != null)
      source == SmartBetSource.advanced
          ? 'Qualità del dossier $dossierQuality/100'
          : 'Dossier preparato ($dossierQuality/100) e inutilizzato nel calcolo locale',
    if (dossierQuality == null && source != SmartBetSource.unknown)
      'Qualità del dossier non misurata',
  ].join(' · ');

  Map<String, dynamic> toJson() => {
    'source': source.name,
    if (issue != null) 'issue': issue!.name,
    if (paused) 'paused': true,
    if (cached) 'cached': true,
    if (homeGames != null) 'homeGames': homeGames,
    if (awayGames != null) 'awayGames': awayGames,
    if (dossierQuality != null) 'dossierQuality': dossierQuality,
  };

  static SmartBetOrigin fromJson(Object? raw, {bool cached = false}) {
    if (raw is! Map) return unknown;
    final source = SmartBetSource.values.asNameMap()[raw['source']];
    final issue = SmartBetIssue.values.asNameMap()[raw['issue']];
    if (source == null || source == SmartBetSource.unknown) return unknown;
    final failure =
        source == SmartBetSource.fallback ||
        source == SmartBetSource.unavailable;
    if (failure != (issue != null) || (raw['paused'] == true && !failure)) {
      return unknown;
    }
    int? number(String key, int max) {
      final v = raw[key];
      return v is int && v >= 0 && v <= max ? v : null;
    }

    return SmartBetOrigin(
      source,
      issue: issue,
      paused: raw['paused'] == true,
      cached: cached || raw['cached'] == true,
      homeGames: number('homeGames', 10),
      awayGames: number('awayGames', 10),
      dossierQuality: number('dossierQuality', 100),
    );
  }
}
