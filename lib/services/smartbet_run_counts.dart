import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/smartbet_origin.dart';
import 'goalvdline_rome_day_window.dart';

/// One outcome per completed analysis request, including requests that
/// stopped before HTTP. No fixture, device, exact time or response payload.
class SmartBetRunCounts {
  static final instance = SmartBetRunCounts();
  static const storageKey = 'smartbet_run_counts_v1';
  Future<void> _tail = Future.value();

  static String day(DateTime now) => GoalVdLineRomeDayWindow.dates(
    now: now,
    windowDays: 1,
  ).single.toIso8601String().substring(0, 10);

  static List<SmartBetRun> _decode(SharedPreferences prefs, DateTime now) {
    final today = DateTime.parse('${day(now)}T00:00:00Z');
    final first = today.subtract(const Duration(days: 30));
    final raw = prefs.getString(storageKey);
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List) throw const FormatException('Conteggi non leggibili');
    return [
      for (final row in data)
        if (row is Map) ?SmartBetRun.parse(row, first, today),
    ];
  }

  Future<void> _enqueue(Future<void> Function(SharedPreferences) action) {
    final task = _tail.then(
      (_) async => action(await SharedPreferences.getInstance()),
    );
    _tail = task.catchError((_) {});
    return task;
  }

  Future<void> add(SmartBetOrigin origin, {DateTime? at}) async {
    if (origin.cached ||
        origin.source == SmartBetSource.local ||
        origin.source == SmartBetSource.unknown) {
      return;
    }
    final now = at ?? DateTime.now();
    try {
      await _enqueue((prefs) async {
        final rows = _decode(prefs, now);
        final today = day(now);
        final existing = rows
            .where(
              (r) =>
                  r.date == today &&
                  r.source == origin.source &&
                  r.issue == origin.issue &&
                  r.paused == origin.paused,
            )
            .firstOrNull;
        if (existing == null) {
          rows.add(
            SmartBetRun(today, origin.source, origin.issue, origin.paused, 1),
          );
        } else {
          existing.count++;
        }
        await prefs.setString(storageKey, jsonEncode(rows));
      });
    } catch (_) {
      // A failure in a diagnostic counter must never change a prediction.
    }
  }

  Future<List<SmartBetRun>> read({DateTime? at}) async {
    await _tail;
    return _decode(await SharedPreferences.getInstance(), at ?? DateTime.now());
  }

  Future<void> clear() => _enqueue((prefs) async {
    await prefs.remove(storageKey);
  });
}

class SmartBetRun {
  SmartBetRun(this.date, this.source, this.issue, this.paused, this.count);
  final String date;
  final SmartBetSource source;
  final SmartBetIssue? issue;
  final bool paused;
  int count;
  Map<String, dynamic> toJson() => {
    'date': date,
    'source': source.name,
    if (issue != null) 'issue': issue!.name,
    if (paused) 'paused': true,
    'count': count,
  };

  static SmartBetRun? parse(Map row, DateTime first, DateTime today) {
    final date = row['date'];
    if (date is! String || date.length != 10) return null;
    final when = DateTime.tryParse('${date}T00:00:00Z');
    final n = row['count'];
    if (when == null ||
        when.isBefore(first) ||
        when.isAfter(today) ||
        !when.toIso8601String().startsWith(date) ||
        n is! int ||
        n < 1) {
      return null;
    }
    final origin = SmartBetOrigin.fromJson(row);
    if (origin.source == SmartBetSource.unknown ||
        origin.source == SmartBetSource.local ||
        origin.cached) {
      return null;
    }
    return SmartBetRun(date, origin.source, origin.issue, origin.paused, n);
  }
}
