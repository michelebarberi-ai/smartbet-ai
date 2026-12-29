import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ai/goalvdline_continuous_strength.dart';
import '../models/smartbet_origin.dart';

/// P21C: fotografia prepartita, locale e separata dallo storico ufficiale.
/// Nessuna quota bookmaker viene conservata o usata nel modello.
class SmartBetSimulationShadowSnapshot {
  /// First fixed 50/50 trial recorded before kick-off. Absent for legacy rows.
  final List<int>? pooledResultV1;
  final GoalVdLineContinuousStrength? continuousStrengthV1;
  final String? officialChoice;
  final String? trialChoiceV1;
  final int fixtureId;
  final String engine;
  final DateTime matchDate;
  final DateTime capturedAt;
  final String modelVersion;
  final double expectedHomeGoals;
  final double expectedAwayGoals;
  final double dataQuality;
  final SmartBetOrigin origin;
  final Map<String, double> originalProbabilities;
  final Map<String, double> simulatedProbabilities;
  final List<String> unsupportedMarkets;

  SmartBetSimulationShadowSnapshot({
    List<int>? pooledResultV1,
    this.continuousStrengthV1,
    this.officialChoice,
    this.trialChoiceV1,
    required this.fixtureId,
    required this.engine,
    required this.matchDate,
    required this.capturedAt,
    required this.modelVersion,
    required this.expectedHomeGoals,
    required this.expectedAwayGoals,
    required this.dataQuality,
    this.origin = SmartBetOrigin.unknown,
    required Map<String, double> originalProbabilities,
    required Map<String, double> simulatedProbabilities,
    required List<String> unsupportedMarkets,
  }) : pooledResultV1 = pooledResultV1 == null
           ? null
           : List.unmodifiable(pooledResultV1),
       originalProbabilities = Map.unmodifiable(originalProbabilities),
       simulatedProbabilities = Map.unmodifiable(simulatedProbabilities),
       unsupportedMarkets = List.unmodifiable(unsupportedMarkets) {
    if (pooledResultV1 != null &&
        (engine != 'SMARTBET' ||
            pooledResultV1.length != 3 ||
            pooledResultV1.any((p) => p < 0 || p > 100) ||
            pooledResultV1.reduce((a, b) => a + b) != 100)) {
      throw ArgumentError('Terna 1X2 non valida');
    }
    if (continuousStrengthV1 != null && engine != 'SMARTBET') {
      throw ArgumentError('Motore non compatibile');
    }
    if (fixtureId <= 0 ||
        engine.isEmpty ||
        modelVersion.isEmpty ||
        !capturedAt.toUtc().isBefore(matchDate.toUtc()) ||
        !expectedHomeGoals.isFinite ||
        !expectedAwayGoals.isFinite ||
        expectedHomeGoals <= 0 ||
        expectedAwayGoals <= 0 ||
        !dataQuality.isFinite ||
        dataQuality < 0 ||
        dataQuality > 1) {
      throw ArgumentError('Snapshot P21C non valido o non prepartita');
    }
    for (final probabilities in [
      this.originalProbabilities,
      this.simulatedProbabilities,
    ]) {
      for (final entry in probabilities.entries) {
        if (entry.key.trim().isEmpty ||
            !entry.value.isFinite ||
            entry.value < 0 ||
            entry.value > 1) {
          throw ArgumentError('Probabilita P21C non valida: ${entry.key}');
        }
      }
    }
  }

  String get key => '$engine|$fixtureId';

  Map<String, dynamic> toJson() => {
    'fixtureId': fixtureId,
    if (pooledResultV1 != null) 'pooledResultV1': pooledResultV1,
    if (continuousStrengthV1 != null)
      'continuousStrengthV1': continuousStrengthV1!.toJson(),
    if (trialChoiceV1 != null) 'officialChoice': officialChoice,
    if (trialChoiceV1 != null) 'trialChoiceV1': trialChoiceV1,
    'engine': engine,
    'matchDate': matchDate.toUtc().toIso8601String(),
    'capturedAt': capturedAt.toUtc().toIso8601String(),
    'modelVersion': modelVersion,
    'expectedHomeGoals': expectedHomeGoals,
    'expectedAwayGoals': expectedAwayGoals,
    'dataQuality': dataQuality,
    if (engine == 'SMARTBET' && origin.source != SmartBetSource.unknown)
      'originV1': origin.toJson(),
    'originalProbabilities': originalProbabilities,
    'simulatedProbabilities': simulatedProbabilities,
    'unsupportedMarkets': unsupportedMarkets,
  };

  static SmartBetSimulationShadowSnapshot fromJson(Map<String, dynamic> json) {
    Map<String, double> probabilities(String key) => (json[key] as Map).map(
      (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
    );
    return SmartBetSimulationShadowSnapshot(
      continuousStrengthV1: json['continuousStrengthV1'] == null
          ? null
          : GoalVdLineContinuousStrength.fromJson(
              json['continuousStrengthV1'] as Map<String, dynamic>,
            ),
      pooledResultV1: (json['pooledResultV1'] as List?)?.cast<int>(),
      fixtureId: (json['fixtureId'] as num).toInt(),
      officialChoice: json['officialChoice'] as String?,
      trialChoiceV1: json['trialChoiceV1'] as String?,
      engine: json['engine'] as String,
      matchDate: DateTime.parse(json['matchDate'] as String),
      capturedAt: DateTime.parse(json['capturedAt'] as String),
      modelVersion: json['modelVersion'] as String,
      expectedHomeGoals: (json['expectedHomeGoals'] as num).toDouble(),
      expectedAwayGoals: (json['expectedAwayGoals'] as num).toDouble(),
      dataQuality: (json['dataQuality'] as num).toDouble(),
      origin: json['engine'] == 'SMARTBET'
          ? SmartBetOrigin.fromJson(json['originV1'])
          : SmartBetOrigin.unknown,
      originalProbabilities: probabilities('originalProbabilities'),
      simulatedProbabilities: probabilities('simulatedProbabilities'),
      unsupportedMarkets: (json['unsupportedMarkets'] as List).cast<String>(),
    );
  }
}

/// Uno snapshot per partita e motore. Il primo resta immutabile.
/// Le scritture concorrenti sullo stesso oggetto sono serializzate.
class SmartBetSimulationShadowStore {
  SmartBetSimulationShadowStore();

  static final SmartBetSimulationShadowStore instance =
      SmartBetSimulationShadowStore();

  static const String storageKey = 'smartbet_p21c_simulation_shadow_v1';

  SharedPreferences? _preferences;
  bool _initialized = false;
  final List<SmartBetSimulationShadowSnapshot> _snapshots = [];
  Future<void> _pending = Future<void>.value();

  List<SmartBetSimulationShadowSnapshot> get snapshots =>
      List.unmodifiable(_snapshots);

  Future<void> initialize() async {
    if (_initialized) return;
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(storageKey);
    final loaded = <SmartBetSimulationShadowSnapshot>[];
    if (raw != null && raw.isNotEmpty) {
      final json = jsonDecode(raw);
      if (json is! List) throw const FormatException('Snapshot P21C corrotti');
      for (final entry in json) {
        loaded.add(
          SmartBetSimulationShadowSnapshot.fromJson(
            Map<String, dynamic>.from(entry as Map),
          ),
        );
      }
    }
    _snapshots
      ..clear()
      ..addAll(loaded);
    _preferences = preferences;
    _initialized = true;
  }

  Future<bool> saveFirst(SmartBetSimulationShadowSnapshot snapshot) {
    final task = _pending.then((_) async {
      await initialize();
      if (_snapshots.any((old) => old.key == snapshot.key)) return false;
      final next = [..._snapshots, snapshot];
      final saved = await _preferences!.setString(
        storageKey,
        jsonEncode(next.map((s) => s.toJson()).toList()),
      );
      if (!saved) throw StateError('Salvataggio snapshot P21C fallito');
      _snapshots.add(snapshot);
      return true;
    });
    _pending = task.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return task;
  }
}
