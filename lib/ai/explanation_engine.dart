import '../services/goalvdline_brain_memory.dart';
import 'confidence_engine.dart';
import 'risk_engine.dart';

/// Deterministic explanation of actual diagnostics, not invented causal
/// stories or a generative explanation of model internals.
class ExplanationEngine {
  const ExplanationEngine();

  List<String> explain(BrainForecast forecast, ForecastEvidence evidence,
      ForecastRiskReview risk) {
    String pct(double x) => (100 * x).toStringAsFixed(1);
    final notes = <String>[
      '${forecast.engine.name} / ${forecast.modelVersion} / ${forecast.parameterVersion}',
      '${forecast.market}: probabilità del modello ${pct(forecast.probability)}%.',
      'Probabilità complementare stimata: ${pct(risk.nonOccurrenceProbability)}%.',
    ];
    switch (evidence.status) {
      case EvidenceStatus.insufficient:
        notes.add('Validazione storica insufficiente per questo segmento e versione.');
        break;
      case EvidenceStatus.incompatible:
        notes.add('Storico non compatibile o non disponibile al momento della previsione.');
        break;
      case EvidenceStatus.measured:
        notes.add('Storico comparabile: ${evidence.sampleSize} partite, '
          '${evidence.distinctDays} giorni; Brier ${evidence.brier!.toStringAsFixed(3)}, '
          'Log Loss ${evidence.logLoss!.toStringAsFixed(3)}.');
        break;
    }
    if (risk.disagreement != null) {
      notes.add('Differenza tra le stime: ${pct(risk.disagreement!)} punti percentuali.');
    }
    if (risk.flags.contains(ForecastRiskFlag.divergence)) {
      notes.add('Divergenza elevata: serve una revisione.');
    }
    if (risk.flags.contains(ForecastRiskFlag.incompleteComparison)) {
      notes.add('Confronto mancante o con dati non comparabili.');
    }
    notes.add('La concordanza non dimostra indipendenza né affidabilità futura.');
    return List.unmodifiable(notes);
  }
}
