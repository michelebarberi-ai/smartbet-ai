import 'package:flutter/material.dart';

import '../models/smartbet_origin.dart';
import '../services/goalvdline_rome_day_window.dart';
import '../services/smartbet_run_counts.dart';
import '../services/smartbet_simulation_shadow_store.dart';

/// Separate counts for repeated calls and immutable first observations.
class SmartBetOriginReport {
  final Map<SmartBetIssue, int> causes = {};
  final Map<SmartBetSource, int> first = {};
  int advanced = 0, fallback = 0, unavailable = 0, paused = 0, cached = 0;
  int get total => advanced + fallback + unavailable;

  SmartBetOriginReport(
    Iterable<SmartBetRun> runs,
    Iterable<SmartBetSimulationShadowSnapshot> snapshots,
    DateTime asOf,
  ) {
    final start = GoalVdLineRomeDayWindow.monthStart(asOf);
    final firstDay = SmartBetRunCounts.day(start);
    final lastDay = SmartBetRunCounts.day(asOf);
    for (final run in runs) {
      if (run.date.compareTo(firstDay) < 0 || run.date.compareTo(lastDay) > 0) {
        continue;
      }
      switch (run.source) {
        case SmartBetSource.advanced:
          advanced += run.count;
        case SmartBetSource.fallback:
          fallback += run.count;
        case SmartBetSource.unavailable:
          unavailable += run.count;
        default:
          continue;
      }
      if (run.paused) {
        paused += run.count;
      } else if (run.issue != null) {
        causes.update(
          run.issue!,
          (v) => v + run.count,
          ifAbsent: () => run.count,
        );
      }
    }
    // The store guarantees one pre-match row per engine and fixture.
    for (final s in snapshots) {
      if (s.engine != 'SMARTBET' ||
          s.capturedAt.isBefore(start) ||
          s.capturedAt.isAfter(asOf)) {
        continue;
      }
      first.update(s.origin.source, (v) => v + 1, ifAbsent: () => 1);
      if (s.origin.cached) cached++;
    }
  }

  String get summary {
    final lines = <String>['Mese in corso · tutti i mercati'];
    if (total == 0) {
      lines.add('In attesa delle prime analisi con origine registrata.');
    } else {
      final rate = (100 * fallback / total)
          .toStringAsFixed(1)
          .replaceAll('.', ',');
      lines.addAll([
        'Calcolo locale sostitutivo in $fallback analisi su $total ($rate%).',
        'Analisi avanzate $advanced · Senza risultato $unavailable',
        'Sono inclusi i tentativi ripetuti. Le letture dalla memoria sono escluse.',
        if (paused > 0) 'Richieste evitate durante una pausa · $paused',
        if (causes.isNotEmpty) 'Cause rilevate fuori dalle pause',
        for (final e in causes.entries) '${e.key.label} · ${e.value}',
      ]);
    }
    if (first.isNotEmpty) {
      int count(SmartBetSource s) => first[s] ?? 0;
      lines.addAll([
        '',
        'Prima previsione salvata per partita, anche in attesa di esito',
        'Avanzata ${count(SmartBetSource.advanced)} · Locale diretta ${count(SmartBetSource.local)} · Locale sostitutiva ${count(SmartBetSource.fallback)}',
        if (cached > 0) 'Di cui recuperate dalla memoria · $cached',
        if (count(SmartBetSource.unknown) > 0)
          'Origine non registrata · ${count(SmartBetSource.unknown)}',
      ]);
    }
    return lines.join('\n');
  }
}

class SmartBetOriginPanel extends StatefulWidget {
  const SmartBetOriginPanel({super.key, required this.asOf});
  final DateTime asOf;
  @override
  State<SmartBetOriginPanel> createState() => _OriginState();
}

class _OriginState extends State<SmartBetOriginPanel> {
  Future<SmartBetOriginReport>? _report;

  Future<SmartBetOriginReport> _load() async {
    final store = SmartBetSimulationShadowStore.instance;
    await store.initialize();
    final runs = await SmartBetRunCounts.instance.read(at: widget.asOf);
    return SmartBetOriginReport(runs, store.snapshots, widget.asOf);
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    dense: true,
    title: const Text(
      'Origine delle analisi SmartBet',
      style: TextStyle(color: Color(0xFF92E6BC), fontWeight: FontWeight.w700),
    ),
    onExpansionChanged: (open) {
      final report = open ? _load() : null;
      setState(() {
        _report = report;
      });
    },
    children: [
      if (_report != null)
        FutureBuilder<SmartBetOriginReport>(
          future: _report,
          builder: (context, state) => Align(
            alignment: Alignment.centerLeft,
            child: Text(
              state.hasError
                  ? 'Conteggi locali non disponibili.'
                  : state.data?.summary ?? 'Lettura in corso…',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        ),
    ],
  );
}
