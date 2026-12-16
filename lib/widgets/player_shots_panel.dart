import 'package:flutter/material.dart';

import '../models/match_model.dart';
import '../services/goalvdline_daily_simulator_memory.dart';
import '../services/italy_schedule_filter.dart';
import '../services/scorer_candidate_service.dart';
import '../services/smartbet_prediction_quantity_policy.dart';
import 'add_to_personal_coupon_button.dart';

class PlayerShotsPanel extends StatefulWidget {
  const PlayerShotsPanel({super.key, required this.loadMatches, this.service});

  final Future<List<MatchModel>> Function() loadMatches;
  final ScorerCandidateService? service;

  @override
  State<PlayerShotsPanel> createState() => _PlayerShotsPanelState();
}

class _PlayerShotsPanelState extends State<PlayerShotsPanel> {
  late final _service = widget.service ?? ScorerCandidateService();
  int _limit = 5;
  bool _busy = false;
  bool _choosing = false;
  String _message = '';
  List<PlayerShotPick> _picks = [];
  final _combo = <int>{};
  bool _single = false;
  final _two = <int>{};

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  String _fixture(MatchModel m) => '${m.homeTeam} – ${m.awayTeam}';

  String _details(MatchModel m) {
    final date = DateTime.parse(m.date).toLocal();
    final time = TimeOfDay.fromDateTime(date).format(context);
    return '${m.country} · ${m.league} · ${date.day}/${date.month} $time';
  }

  Future<MatchModel?> _choose(List<MatchModel> matches) {
    var query = '';
    return showModalBottomSheet<MatchModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: FractionallySizedBox(
          heightFactor: 0.8,
          child: StatefulBuilder(builder: (ctx, update) {
            final visible = matches.where((m) =>
                '${_fixture(m)} ${m.league}'.toLowerCase().contains(query)).toList();
            return Column(children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search), hintText: 'Squadra o competizione',
                  ),
                  onChanged: (v) => update(() => query = v.trim().toLowerCase()),
                ),
              ),
              if (visible.isEmpty) const Text('Nessuna partita trovata'),
              Expanded(child: ListView.builder(
                itemCount: visible.length,
                itemBuilder: (_, i) => ListTile(
                  title: Text(_fixture(visible[i])),
                  subtitle: Text(_details(visible[i])),
                  onTap: () => Navigator.pop(ctx, visible[i]),
                ),
              )),
            ]);
          }),
        ),
      ),
    );
  }

  Future<void> _run(bool single) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = 'Carico le partite…';
    });
    try {
      final all = await widget.loadMatches();
      if (!mounted) return;
      final now = DateTime.now();
      final matches = all.where((m) =>
          PlayerShots.eligible(m, now) && ItalyScheduleFilter.allows(m)).toList();
      if (matches.isEmpty) {
        setState(() {
          _picks = [];
          _combo.clear();
          _message = 'Nessuna partita futura con stagione e squadre disponibili.';
        });
        return;
      }
      final List<MatchModel> scan;
      if (single) {
        setState(() {
          _choosing = true;
          _message = '';
        });
        final chosen = await _choose(matches);
        if (!mounted) return;
        if (chosen == null) return;
        scan = [chosen];
      } else {
        matches.sort((a, b) => b.aiWeight.compareTo(a.aiWeight));
        scan = matches.take(SmartBetPredictionQuantityPolicy.scorerMatchesToScan(_limit)).toList();
      }
      setState(() {
        _choosing = false;
        _two.clear();
        _single = single;
        _combo.clear();
        _picks = [];
      });
      final archive = <int, DailySimulatorMemoryRecord>{};
      try {
        for (final r in await DailySimulatorMemory.instance.records()) {
          archive[r.forecast.fixtureId] = r;
        }
      } catch (_) {
        // The individual model works without the optional team forecast.
      }
      final found = <PlayerShotPick>[];
      var failed = 0;
      for (var i = 0; i < scan.length; i++) {
        if (!mounted) return;
        final match = scan[i];
        setState(() => _message = '${i + 1}/${scan.length} · ${_fixture(match)}');
        try {
          found.addAll(await _service.shotsForMatch(match, record: archive[match.fixtureId]));
        } catch (_) {
          failed++;
        }
      }
      if (!mounted) return;
      found.sort(PlayerShotPick.compare);
      final count = <int, int>{};
      final seen = <int>{};
      final selected = <PlayerShotPick>[];
      for (final p in found) {
        final id = p.match.fixtureId;
        if (!PlayerShots.eligible(p.match, DateTime.now()) ||
            (!single && (count[id] ?? 0) >= 2) || !seen.add(p.id)) continue;
        selected.add(p);
        count[id] = (count[id] ?? 0) + 1;
        if (!single && selected.length >= _limit) break;
      }
      setState(() {
        _picks = selected;
        _message = [
          if (single) _fixture(scan.first) else '${scan.length} partite esaminate',
          if (failed > 0) 'Dati non disponibili per $failed su ${scan.length}. Riprova più tardi.',
          if (selected.isEmpty && failed < scan.length)
            'Nessun giocatore con dati sufficienti e stima sopra la soglia.',
        ].join('\n');
      });
    } catch (_) {
      if (mounted) setState(() {
        _picks = [];
        _combo.clear();
        _message = 'Impossibile caricare le partite. Riprova tra poco.';
      });
    } finally {
      if (mounted) setState(() {
        _busy = false;
        _choosing = false;
      });
    }
  }

  Widget _save(MatchModel m, String market, {double? chance}) {
    return AddToPersonalCouponButton(
      fixtureId: m.fixtureId.toString(), match: _fixture(m),
      country: m.country, league: m.league, kickoffAt: DateTime.parse(m.date),
      market: market, prematchOnly: true, experimental: chance != null,
      source: 'Tiri in porta · 90 minuti · verifica manuale',
      probability: chance == null ? null : chance * 100,
    );
  }

  String _percent(double p) => '${(100 * p).toStringAsFixed(1).replaceAll(".", ",")}%';

  Widget _card(PlayerShotPick p) {
    final picked = _combo.contains(p.id);
    final two = _two.contains(p.id);
    final role = switch (p.role.toLowerCase()) {
      'attacker' || 'forward' || 'f' => 'Attaccante',
      'midfielder' || 'm' => 'Centrocampista',
      'defender' || 'd' => 'Difensore',
      _ => p.role,
    };
    return Card(
      color: const Color(0xff142c40),
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_details(p.match), style: const TextStyle(color: Colors.white70)),
          Text(_fixture(p.match)),
          const SizedBox(height: 12),
          Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 21)),
          Text('${p.team} · $role'),
          Text(p.confirmed ? 'Titolare confermato' : 'Formazione da confermare',
            style: TextStyle(color: p.confirmed ? Colors.greenAccent : Colors.orangeAccent)),
          const SizedBox(height: 12),
          Text('Over 0,5   ${_percent(p.estimate.atLeastOne)}',
            style: const TextStyle(color: Colors.greenAccent, fontSize: 22, fontWeight: FontWeight.bold)),
          Text('Over 1,5   ${_percent(p.estimate.atLeastTwo)}'),
          const SizedBox(height: 8),
          Text('Stagione ${p.match.season} · ${p.onTarget} nello specchio in ${p.minutes} min · '
              '${(90 * p.onTarget / p.minutes).toStringAsFixed(2).replaceAll(".", ",")} ogni 90 min'),
          Text('Titolare in ${p.starts} presenze su ${p.appearances} con dati'),
          if (p.simulatedGoals != null)
            Text('Contesto simulatore · ${p.simulatedGoals!.toStringAsFixed(2)} gol medi di squadra'),
          const SizedBox(height: 8),
          if (_single && p.confirmed)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Includi nella combo Over 0,5'),
              value: picked,
              onChanged: !picked && _combo.length >= 5 ? null : (v) => setState(() {
                if (v == true) {
                  _combo.add(p.id);
                } else {
                  _combo.remove(p.id);
                }
              }),
            ),
          const Text('Linea da salvare per il singolo'),
          Wrap(spacing: 8, children: [
            for (final second in [false, true])
              ChoiceChip(
                label: Text(second ? 'Over 1,5' : 'Over 0,5'),
                selected: two == second,
                onSelected: (_) => setState(() {
                  if (second) {
                    _two.add(p.id);
                  } else {
                    _two.remove(p.id);
                  }
                }),
              ),
          ]),
          _save(p.match, p.market(two), chance: p.probability(two)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final combo = _picks.where((p) => _combo.contains(p.id)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return DefaultTextStyle.merge(
      style: const TextStyle(color: Colors.white, height: 1.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Tiri in porta giocatori', style: TextStyle(
          fontWeight: FontWeight.bold, fontSize: 21, color: Colors.greenAccent,
        )),
        const Text('Stime sperimentali riferite alla partecipazione del giocatore. '
          'Il mercato che comprende anche pali e traverse può avere un esito diverso.'),
        const SizedBox(height: 10),
        const Text('Massimo giocatori nella ricerca automatica'),
        Wrap(spacing: 6, children: [
          for (final n in SmartBetPredictionQuantityPolicy.scorerCounts)
            ChoiceChip(label: Text('$n'), selected: _limit == n,
              onSelected: _busy ? null : (_) => setState(() {
                _limit = n;
                if (!_single) {
                  _picks = [];
                  _message = '';
                }
              })),
        ]),
        FilledButton.icon(onPressed: _busy ? null : () => _run(false),
          icon: const Icon(Icons.manage_search), label: const Text('Cerca tiratori')),
        OutlinedButton.icon(onPressed: _busy ? null : () => _run(true),
          icon: const Icon(Icons.sports_soccer), label: const Text('Scegli una partita')),
        const Text('Per la combo scegli una partita e seleziona da 2 a 5 titolari confermati.'),
        const ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Come viene fatta la stima'),
          children: [Text('Dati della squadra nella stagione, anche su più competizioni. '
            'Servono almeno 5 presenze, 270 minuti e un tiro nello specchio. '
            'Prima della formazione ufficiale è richiesto il 60% di partenze da titolare sulle presenze. '
            'La stima usa ruolo e minuti medi. Una simulazione completa già salvata può '
            'variare il numero atteso di tiri fino al 10%. Soglia Over 0,5 del 18%. '
            'Le quote e i gol segnati dal giocatore non entrano nel calcolo.')],
        ),
        if (_busy && !_choosing) const LinearProgressIndicator(),
        if (_message.isNotEmpty) Text(_message),
        if (!_busy) ...[
          for (final p in _picks) _card(p),
          if (_single && _picks.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Combo Over 0,5 · ${combo.length}/5 titolari'),
            if (combo.length >= 2) ...[
              Text(combo.map((p) => p.name).join(' · ')),
              const Text('Almeno un tiro nello specchio ciascuno. Verifica manuale. '
                'Gli esiti possono essere correlati, perciò la probabilità complessiva non viene calcolata.'),
              _save(combo.first.match, 'Combo tiri in porta · Over 0.5 ciascuno · '
                  '${combo.map((p) => p.label).join(" + ")}'),
            ],
          ],
        ],
      ]),
    );
  }
}
