import 'package:flutter/material.dart';
import '../widgets/add_to_personal_coupon_button.dart';

import '../ai/smartcore.dart';
import '../models/analysis_result.dart';
import '../models/match_model.dart';
import '../repositories/match_repository.dart';
import '../services/italy_schedule_filter.dart';
import '../services/scorer_candidate_service.dart';
import '../services/smartbet_prediction_quantity_policy.dart';
import '../services/smartbet_device_learning_preferences.dart';
import '../services/smartbet_scorer_learning_service.dart';

enum _ScorerPeriod { today, next2Days, next3Days, custom }
enum _PlayerMarket { scorer, shotOnTarget }

class ScorersScreen extends StatefulWidget {
  const ScorersScreen({super.key});

  @override
  State<ScorersScreen> createState() => _ScorersScreenState();
}

class _ScorersScreenState extends State<ScorersScreen> {
  int _wantedScorers = SmartBetPredictionQuantityPolicy.scorerMin;
  _PlayerMarket _market = _PlayerMarket.scorer;
  static const int _maximumMatchesToPreAnalyze = 12;
  int get _matchesForPlayerScan =>
      SmartBetPredictionQuantityPolicy.scorerMatchesToScan(_wantedScorers);
  static const int _preBatchSize = 3;

  final ScorerCandidateService _service = ScorerCandidateService();
  final SmartBetScorerLearningStore _scorerLearning =
      SmartBetScorerLearningStore();

  final List<ScorerCandidate> _results = [];

  bool _loading = false;
  String? _error;

  _ScorerPeriod _period = _ScorerPeriod.today;
  DateTimeRange? _customPeriod;
  String _phase = 'idle';
  int _processed = 0;
  int _total = 0;

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  bool _isUpcoming(MatchModel match) {
    try {
      return DateTime.parse(match.date).toLocal().isAfter(DateTime.now());
    } catch (_) {
      return false;
    }
  }

  String _formatTime(String raw) {
    try {
      final date = DateTime.parse(raw).toLocal();
      final hour = date.hour.toString().padLeft(2, '0');
      final minute = date.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } catch (_) {
      return '';
    }
  }

  // ============================================================
  // PERIODO PARTITE
  // ============================================================

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  String _shortDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month';
  }

  String get _periodLabel {
    switch (_period) {
      case _ScorerPeriod.today:
        return 'Oggi';

      case _ScorerPeriod.next2Days:
        return '2 giorni';

      case _ScorerPeriod.next3Days:
        return 'Prossimi 3 giorni';

      case _ScorerPeriod.custom:
        final range = _customPeriod;

        if (range == null) {
          return 'Personalizzato';
        }

        return '${_shortDate(range.start)} - '
            '${_shortDate(range.end)}';
    }
  }

  List<DateTime> _selectedDates() {
    final today = _dateOnly(DateTime.now());

    switch (_period) {
      case _ScorerPeriod.today:
        return [today];

      case _ScorerPeriod.next2Days:
        return [today, today.add(const Duration(days: 1))];

      case _ScorerPeriod.next3Days:
        return List<DateTime>.generate(
          3,
          (index) => today.add(Duration(days: index)),
        );

      case _ScorerPeriod.custom:
        final range = _customPeriod;

        if (range == null) {
          return [today];
        }

        final start = _dateOnly(range.start);
        final end = _dateOnly(range.end);

        final days = end.difference(start).inDays + 1;

        return List<DateTime>.generate(
          days,
          (index) => start.add(Duration(days: index)),
        );
    }
  }

  Future<List<MatchModel>> _loadMatchesForSelectedPeriod() async {
    final dates = _selectedDates();

    final today = _dateOnly(DateTime.now());

    final batches = await Future.wait(
      dates.map((date) {
        if (_dateOnly(date) == today) {
          return MatchRepository.getTodayMatches();
        }

        return MatchRepository.getMatchesByDate(date);
      }),
    );

    final unique = <int, MatchModel>{};

    for (final batch in batches) {
      for (final match in batch) {
        unique[match.fixtureId] = match;
      }
    }

    final matches = unique.values.toList();

    matches.sort((a, b) {
      try {
        return DateTime.parse(a.date).compareTo(DateTime.parse(b.date));
      } catch (_) {
        return 0;
      }
    });

    return matches;
  }

  Future<void> _selectCustomPeriod() async {
    final today = _dateOnly(DateTime.now());

    final initialRange =
        _customPeriod ??
        DateTimeRange(start: today, end: today.add(const Duration(days: 2)));

    final selected = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
      initialDateRange: initialRange,
      helpText: 'Periodo marcatori GoalVdLine',
      saveText: 'CONFERMA',
    );

    if (selected == null || !mounted) {
      return;
    }

    final length =
        _dateOnly(selected.end).difference(_dateOnly(selected.start)).inDays +
        1;

    if (length > 7) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Per ora puoi selezionare '
            'un massimo di 7 giorni.',
          ),
        ),
      );

      return;
    }

    setState(() {
      _period = _ScorerPeriod.custom;
      _customPeriod = selected;

      _results.clear();
      _error = null;
      _phase = 'idle';
      _processed = 0;
      _total = 0;
    });
  }

  Future<void> _generate() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _phase = 'matches';
      _processed = 0;
      _total = 0;
      _results.clear();
    });

    try {
      // Nessuna chiamata AI per l'apprendimento. Al massimo 3 fixture
      // pregresse: verifica solo match terminati con eventi coerenti.
      var learningRecords = <SmartBetScorerLearningRecord>[];
      var learningEnabled = false;
      if (_market == _PlayerMarket.scorer) {
        try {
          await _scorerLearning.initialize();
          await SmartBetScorerResultResolver(
            store: _scorerLearning,
          ).resolvePending(maximumFixtures: 3);
          learningRecords = _scorerLearning.records;
        } catch (error) {
          debugPrint('SCORER LOCAL LEARNING UNAVAILABLE: $error');
        }
        learningEnabled = await const SmartBetDeviceLearningPreferences()
            .loadEnabled();
      }
      final learningCutoff = DateTime.now().toUtc();

      final allMatches = await _loadMatchesForSelectedPeriod();

      final matches =
          allMatches
              .where(
                (match) =>
                    match.hasTeamIds &&
                    match.fixtureId > 0 &&
                    _isUpcoming(match) &&
                    ItalyScheduleFilter.allows(match),
              )
              .toList()
            ..sort((a, b) => b.aiWeight.compareTo(a.aiWeight));

      if (matches.isEmpty) {
        if (!mounted) return;

        setState(() {
          _loading = false;
          _phase = 'done';
          _error = 'Non ci sono partite future idonee per '
              '${_market == _PlayerMarket.scorer ? 'la ricerca marcatori' : 'l’analisi dei tiri in porta'}.';
        });
        return;
      }

      final scanMatches = matches.take(_maximumMatchesToPreAnalyze).toList();

      if (!mounted) return;

      setState(() {
        _phase = 'scan';
        _processed = 0;
        _total = scanMatches.length;
      });

      final prelim = <_ScorerMatchCandidate>[];

      for (var start = 0; start < scanMatches.length; start += _preBatchSize) {
        final end = (start + _preBatchSize).clamp(0, scanMatches.length);

        final batch = scanMatches.sublist(start, end);

        final analyzed = await Future.wait(
          batch.map((match) async {
            try {
              final analysis = await SmartCore.analyze(match);

              return _ScorerMatchCandidate(
                match: match,
                analysis: analysis,
                attackScore: _attackScore(analysis),
              );
            } catch (_) {
              return null;
            }
          }),
        );

        prelim.addAll(analyzed.whereType<_ScorerMatchCandidate>());

        if (!mounted) return;

        setState(() {
          _processed = end;
        });
      }

      if (prelim.isEmpty) {
        if (!mounted) return;

        setState(() {
          _loading = false;
          _phase = 'done';
          _error =
              'GoalVdLine non è riuscito a costruire la shortlist delle partite.';
        });
        return;
      }

      prelim.sort((a, b) {
        final scoreCompare = b.attackScore.compareTo(a.attackScore);

        if (scoreCompare != 0) {
          return scoreCompare;
        }

        return b.analysis.smartScore.compareTo(a.analysis.smartScore);
      });

      final playerMatches = prelim.take(_matchesForPlayerScan).toList();

      if (!mounted) return;

      setState(() {
        _phase = 'players';
        _processed = 0;
        _total = playerMatches.length;
      });

      final allCandidates = <ScorerCandidate>[];

      for (var i = 0; i < playerMatches.length; i++) {
        final item = playerMatches[i];

        try {
          final candidates = await _service.buildForMatch(
            match: item.match,
            analysis: item.analysis,
          );

          allCandidates.addAll(candidates);
        } catch (_) {
          // Una singola partita non deve fermare l'intera ricerca.
        }

        final snapshot = _selectFinalCandidates(allCandidates);

        if (!mounted) return;

        setState(() {
          _processed = i + 1;
          _results
            ..clear()
            ..addAll(snapshot);
        });
      }

      // Correzioni marcatori indipendenti dai mercati di partita.
      // Un solo split temporale validato e nessuna correzione se OFF.
      final calibratedCandidates = <ScorerCandidate>[];
      for (final candidate in allCandidates) {
        if (_market == _PlayerMarket.shotOnTarget) {
          calibratedCandidates.add(candidate);
          continue;
        }
        final correction = SmartBetScorerCalibrationService.evaluate(
          records: learningRecords,
          startedAt: learningCutoff,
          currentFixtureId: candidate.match.fixtureId,
          originalProbability: candidate.probability,
          optedIn: learningEnabled,
        );
        calibratedCandidates.add(
          correction.applied
              ? candidate.withCalibratedProbability(
                  calibrated: correction.probability,
                  validatedFixtures: correction.validatedFixtures,
                )
              : candidate,
        );
      }
      final finalResults = _selectFinalCandidates(calibratedCandidates);

      // Salva SOLO le stime originali, prima della partita e una volta
      // per coppia fixture/giocatore. Le analisi precedenti non si toccano.
      try {
        final recordedAt = DateTime.now().toUtc();
        if (_market == _PlayerMarket.scorer) {
          await _scorerLearning.capture([
            for (final candidate in finalResults)
              if (DateTime.tryParse(candidate.match.date) != null)
                SmartBetScorerLearningRecord(
                  fixtureId: candidate.match.fixtureId,
                  playerId: candidate.playerId,
                  playerName: candidate.playerName,
                  kickoffAt: DateTime.parse(candidate.match.date).toUtc(),
                  predictedAt: recordedAt,
                  originalProbability:
                      candidate.originalProbability ?? candidate.probability,
                ),
          ]);
        }
      } catch (error) {
        debugPrint('SCORER HISTORY CAPTURE ERROR: $error');
      }

      if (!mounted) return;

      setState(() {
        _results
          ..clear()
          ..addAll(finalResults);

        _loading = false;
        _phase = 'done';

        if (_results.isEmpty) {
          _error = 'GoalVdLine non ha trovato giocatori con dati '
              'sufficientemente solidi per questo mercato. '
              'Nessun nome viene forzato.';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _phase = 'done';
        _error = _friendlyError(e);
      });
    }
  }

  double _attackScore(AnalysisResult analysis) {
    final expectedGoals =
        analysis.expectedHomeGoals + analysis.expectedAwayGoals;

    final xgScore = expectedGoals > 0 ? expectedGoals * 22.0 : 0.0;

    return xgScore +
        analysis.over25Probability * 0.50 +
        analysis.goalProbability * 0.25 +
        analysis.smartScore * 0.15;
  }

  List<ScorerCandidate> _selectFinalCandidates(List<ScorerCandidate> source) {
    final sorted = [...source]
      ..sort(
        (a, b) => _market == _PlayerMarket.scorer
            ? b.rankScore.compareTo(a.rankScore)
            : b.shotOnTargetRankScore.compareTo(a.shotOnTargetRankScore),
      );

    final selected = <ScorerCandidate>[];
    final perFixture = <int, int>{};
    final seenPlayers = <int>{};

    for (final candidate in sorted) {
      if (seenPlayers.contains(candidate.playerId)) {
        continue;
      }

      final fixtureCount = perFixture[candidate.match.fixtureId] ?? 0;

      if (fixtureCount >= 2) {
        continue;
      }

      // Con formazione ufficiale disponibile non mostriamo un panchinaro
      // nella selezione finale.
      if (candidate.officialLineupKnown && !candidate.confirmedStarter) {
        continue;
      }

      if (_market == _PlayerMarket.shotOnTarget &&
          candidate.shotOnTargetProbability < 0.18) {
        continue;
      }

      selected.add(candidate);
      seenPlayers.add(candidate.playerId);
      perFixture[candidate.match.fixtureId] = fixtureCount + 1;

      if (selected.length >= _wantedScorers) {
        break;
      }
    }

    return selected;
  }

  String _friendlyError(Object error) {
    final raw = error.toString().toLowerCase();

    if (raw.contains('socket') ||
        raw.contains('host lookup') ||
        raw.contains('network')) {
      return 'Impossibile collegarsi ai servizi GoalVdLine. '
          'Controlla la connessione e riprova.';
    }

    if (raw.contains('timeout')) {
      return 'I servizi stanno impiegando troppo tempo a rispondere. '
          'Riprova tra poco.';
    }

    return 'Non è stato possibile completare l’analisi dei giocatori.';
  }

  String get _progressTitle {
    switch (_phase) {
      case 'matches':
        return 'Caricamento partite: $_periodLabel…';
      case 'scan':
        return 'Scansione partite: $_processed / $_total';
      case 'players':
        return 'Analisi giocatori: $_processed / $_total';
      default:
        return 'GoalVdLine sta lavorando…';
    }
  }

  String get _progressSubtitle {
    switch (_phase) {
      case 'scan':
        return 'GoalVdLine individua le partite con il miglior potenziale offensivo.';
      case 'players':
        return 'Gol, minuti, titolarità, tiri, assenze e formazioni vengono incrociati.';
      default:
        return 'Preparazione della shortlist giocatori.';
    }
  }

  Widget _scorerCountSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'NUMERO DI GIOCATORI',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final number in SmartBetPredictionQuantityPolicy.scorerCounts)
              ChoiceChip(
                label: Text('$number'),
                selected: _wantedScorers == number,
                selectedColor: const Color(0xFF00C853),
                backgroundColor: const Color(0xFF1F2937),
                side: BorderSide(
                  color: _wantedScorers == number
                      ? const Color(0xFF00C853)
                      : Colors.white12,
                ),
                labelStyle: TextStyle(
                  color: _wantedScorers == number
                      ? Colors.white
                      : Colors.white70,
                  fontWeight: FontWeight.bold,
                ),
                onSelected: _loading
                    ? null
                    : (selected) {
                        if (!selected || _wantedScorers == number) return;
                        setState(() {
                          _wantedScorers = number;
                          _results.clear();
                          _error = null;
                          _phase = 'idle';
                          _processed = 0;
                          _total = 0;
                        });
                      },
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Cambiare il numero non avvia analisi. Premi AVVIA ANALISI per '
          '${_market == _PlayerMarket.scorer ? 'cercare i marcatori' : 'cercare i tiri in porta'}.',
          style: TextStyle(color: Colors.white38, fontSize: 10, height: 1.3),
        ),
      ],
    );
  }

  Widget _marketSelector() {
    Widget chip(_PlayerMarket market, String label, IconData icon) {
      final selected = _market == market;
      return ChoiceChip(
        avatar: Icon(icon, size: 17, color: selected ? Colors.white : Colors.white54),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
        onSelected: _loading
            ? null
            : (_) {
                if (_market == market) return;
                setState(() {
                  _market = market;
                  _results.clear();
                  _error = null;
                  _phase = 'idle';
                  _processed = 0;
                  _total = 0;
                });
              },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'MERCATO GIOCATORE',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_PlayerMarket.scorer, 'POSSIBILI MARCATORI', Icons.sports_soccer),
            chip(_PlayerMarket.shotOnTarget, 'TIRI IN PORTA', Icons.adjust),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          _market == _PlayerMarket.scorer
              ? 'Probabilità di segnare almeno un gol nei 90 minuti.'
              : 'Probabilità di effettuare almeno un tiro nello specchio nei 90 minuti.',
          style: const TextStyle(color: Colors.white38, fontSize: 10, height: 1.3),
        ),
      ],
    );
  }

  Widget _periodSelector() {
    Widget chip(_ScorerPeriod period, String label) {
      final selected = _period == period;

      return ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: const Color(0xFF00C853),
        backgroundColor: const Color(0xFF1F2937),
        side: BorderSide(
          color: selected ? const Color(0xFF00C853) : Colors.white12,
        ),
        labelStyle: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
        onSelected: _loading
            ? null
            : (_) async {
                if (period == _ScorerPeriod.custom) {
                  await _selectCustomPeriod();
                  return;
                }

                if (_period == period) {
                  return;
                }

                setState(() {
                  _period = period;

                  _results.clear();
                  _error = null;
                  _phase = 'idle';
                  _processed = 0;
                  _total = 0;
                });
              },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PERIODO PARTITE',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_ScorerPeriod.today, 'OGGI'),
            chip(_ScorerPeriod.next2Days, '2 GIORNI'),
            chip(_ScorerPeriod.next3Days, '3 GIORNI'),
            chip(_ScorerPeriod.custom, 'PERSONALIZZATO'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Periodo selezionato: '
          '$_periodLabel',
          style: const TextStyle(
            color: Color(0xFF00C853),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _hero() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF00C853), Color(0xFF009688)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sports_soccer, color: Colors.white),
              SizedBox(width: 10),
              Text(
                '${_market == _PlayerMarket.scorer ? 'MARCATORI' : 'TIRI IN PORTA'} • ${_periodLabel.toUpperCase()}',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          SizedBox(height: 11),
          Text(
            'GoalVdLine cerca fino a $_wantedScorers giocatori con il profilo più '
            'interessante nelle partite del periodo selezionato. Nessun risultato '
            'viene inserito solo per raggiungere il numero richiesto.',
            style: TextStyle(color: Colors.white, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _progressCard() {
    final value = _total > 0
        ? (_processed / _total).clamp(0.0, 1.0).toDouble()
        : null;

    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          LinearProgressIndicator(
            value: value,
            minHeight: 7,
            borderRadius: BorderRadius.circular(20),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Color(0xFF9FE0A5),
                ),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  _progressTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _progressSubtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric({required String label, required String value}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF111827),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38, fontSize: 9),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _candidateCard(ScorerCandidate item, int position) {
    final time = _formatTime(item.match.date);
    final isScorer = _market == _PlayerMarket.scorer;
    final marketProbability = isScorer
        ? item.probability
        : item.shotOnTargetProbability;

    final competition = [
      item.match.country,
      item.match.league,
    ].where((value) => value.trim().isNotEmpty).join(' • ');

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF00C853).withValues(alpha: 0.34),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: AddToPersonalCouponButton(
              fixtureId: item.match.fixtureId.toString(),
              match: '${item.match.homeTeam} - ${item.match.awayTeam}',
              country: item.match.country,
              league: item.match.league,
              kickoffAt: DateTime.tryParse(item.match.date),
              market: isScorer
                  ? 'Marcatore: ${item.playerName}'
                  : 'Tiro in porta: ${item.playerName} Over 0.5',
              source: isScorer
                  ? 'Possibili Marcatori · giocatore singolo 90 minuti'
                  : 'Tiri in porta giocatori · Over 0.5 nei 90 minuti',
              prematchOnly: true,
              probability: marketProbability * 100,
            ),
          ),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF00C853),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$position',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  competition,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
              if (time.isNotEmpty)
                Text(
                  time,
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            item.playerName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            item.teamName,
            style: const TextStyle(
              color: Color(0xFF9FE0A5),
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            '${item.match.homeTeam} - ${item.match.awayTeam}',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        !isScorer
                            ? 'ALMENO 1 TIRO IN PORTA'
                            : item.originalProbability == null
                                ? 'PROBABILITÀ GOALVDLINE'
                                : 'PROB. MARCATORE CALIBRATA',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${(marketProbability * 100).round()}%',
                        style: const TextStyle(
                          color: Color(0xFF00C853),
                          fontSize: 29,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (isScorer && item.originalProbability != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Originale: '
                          '${(item.originalProbability! * 100).round()}% · '
                          'Validazione: ${item.learningValidationFixtures} partite',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 9,
                          ),
                        ),
                      ],
                      const SizedBox(height: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isScorer
                              ? '2+ GOL  ${(item.braceProbability * 100).round()}%'
                              : '2+ TIRI IN PORTA  ${(item.twoPlusShotsOnTargetProbability * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'DISPONIBILITÀ',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        item.availabilityLabel,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: item.confirmedStarter
                              ? const Color(0xFF00C853)
                              : Colors.orangeAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (isScorer && item.odd != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.sell_outlined,
                    color: Colors.white54,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '@ ${item.odd!.odd.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.odd!.bookmaker,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 11),
          Row(
            children: [
              _metric(label: 'Gol', value: '${item.seasonGoals}'),
              const SizedBox(width: 7),
              _metric(
                label: 'Gol / 90',
                value: item.goalsPer90.toStringAsFixed(2),
              ),
              const SizedBox(width: 7),
              _metric(
                label: 'Tiri porta / 90',
                value: item.shotsOnTargetPer90.toStringAsFixed(2),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Icon(
                Icons.insights_outlined,
                color: Colors.white38,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Potenziale squadra: '
                  '${item.teamExpectedGoals.toStringAsFixed(2)} gol attesi • '
                  '${item.appearances} presenze',
                  style: const TextStyle(
                    color: Color(0x73FFFFFF),
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _manualStartCard() {
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x6600C853)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.play_circle_outline,
            color: Color(0xFF00C853),
            size: 32,
          ),
          const SizedBox(height: 10),
          const Text(
            'ANALISI SU RICHIESTA',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Nessuna analisi viene avviata automaticamente. '
            'Controlla le opzioni e premi il pulsante quando sei pronto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, height: 1.35),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _loading ? null : _generate,
            icon: const Icon(Icons.play_arrow),
            label: const Text('AVVIA ANALISI'),
          ),
        ],
      ),
    );
  }

  Widget _emptyOrError() {
    if (_error == null) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Icon(Icons.info_outline, color: Colors.orangeAccent, size: 34),
          const SizedBox(height: 10),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loading ? null : _generate,
            icon: const Icon(Icons.refresh),
            label: const Text('RIPROVA'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: const Text(
          'Giocatori GoalVdLine',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                child: SizedBox(
                  width: 23,
                  height: 23,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          else
            IconButton(
              tooltip: _results.isNotEmpty || _error != null
                  ? 'Rigenera'
                  : 'Avvia analisi',
              onPressed: _generate,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        children: [
          _hero(),

          const SizedBox(height: 16),

          _marketSelector(),
          const SizedBox(height: 15),
          _scorerCountSelector(),
          const SizedBox(height: 15),
          _periodSelector(),

          if (!_loading && _results.isEmpty && _error == null)
            _manualStartCard(),
          if (_loading) _progressCard(),
          if (_results.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text(
              _loading
                  ? '${_market == _PlayerMarket.scorer ? 'MARCATORI' : 'TIRI IN PORTA'} PROVVISORI • ${_results.length}/$_wantedScorers'
                  : 'I MIGLIORI ${_results.length} • '
                        '${_periodLabel.toUpperCase()}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (_loading) ...[
              const SizedBox(height: 5),
              const Text(
                'La classifica può aggiornarsi mentre GoalVdLine continua l’analisi.',
                style: TextStyle(color: Colors.white38, fontSize: 10),
              ),
            ],
            ...List.generate(
              _results.length,
              (index) => _candidateCard(_results[index], index + 1),
            ),
          ],
          if (!_loading) _emptyOrError(),
          const SizedBox(height: 18),
          Text(
            _market == _PlayerMarket.scorer
                ? 'Stime statistiche a scopo informativo. La probabilità di segnare dipende anche da titolarità, minuti effettivi e dinamica della partita.'
                : 'Stime statistiche a scopo informativo. Il tiro in porta richiede dati individuali verificati; titolarità e minuti effettivi possono cambiare il risultato.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white30, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _ScorerMatchCandidate {
  final MatchModel match;
  final AnalysisResult analysis;
  final double attackScore;

  const _ScorerMatchCandidate({
    required this.match,
    required this.analysis,
    required this.attackScore,
  });
}
