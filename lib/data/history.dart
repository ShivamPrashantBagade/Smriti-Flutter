import 'dart:convert';

import 'models.dart';
import 'time.dart';

class DayDrill {
  const DayDrill(this.name, this.minute, this.minutes, this.done, this.theme);
  final String name, theme;
  final int minute, minutes;
  final bool done;
}

/// The purusharth of one date. A date's summary is frozen once the day is over and kept in history.json,
/// about 300 bytes a day, so the Journey stays fast for years.
class DaySummary {
  const DaySummary(this.date, this.scheduled, this.done, this.seconds, this.drills);
  final DateTime date;
  final int scheduled, done, seconds;
  final List<DayDrill> drills;
  bool get complete => scheduled > 0 && done >= scheduled;
  bool get rest => scheduled == 0;
  int get minutes => (seconds + 30) ~/ 60;
}

enum DayStatus { complete, some, none, inProgress, rest, noRecord }

DaySummary buildDay(AppState s, DateTime day) {
  final comps = [for (final c in s.completions) if (c.date == day) c];
  final doneIds = {for (final c in comps) if (c.full) c.drillId};
  final sched = [for (final d in s.drills) if (d.enabled && d.runsOn(day)) d];
  final ids = {for (final d in sched) d.id};
  final rows = [for (final d in sched) DayDrill(d.name, d.minute, d.duration, doneIds.contains(d.id), d.theme)];
  final done = rows.where((r) => r.done).length;
  // Drills done that were not on the schedule that day.
  final seen = <String>{};
  for (final c in comps) {
    if (!c.full || ids.contains(c.drillId) || !seen.add(c.drillId)) continue;
    final d = s.drill(c.drillId);
    rows.add(DayDrill(d?.name ?? 'Drill', minuteOf(fromMs(c.atMs - c.seconds * 1000)), (c.seconds + 30) ~/ 60, true, d?.theme ?? ''));
  }
  rows.sort((a, b) => a.minute.compareTo(b.minute));
  return DaySummary(day, sched.length, done, comps.fold(0, (n, c) => n + c.seconds), rows);
}

DayStatus dayStatus(DaySummary? d, DateTime today) {
  if (d == null) return DayStatus.noRecord;
  if (d.complete) return DayStatus.complete;
  if (d.date == today && !d.rest) return DayStatus.inProgress;
  if (d.rest) return DayStatus.rest;
  return d.done > 0 || d.seconds >= 60 ? DayStatus.some : DayStatus.none;
}

int dayNumber(DateTime start, DateTime day) => daysBetween(start, day) + 1;

/// (current, best) streak of complete days. A rest day neither breaks nor adds; today breaks nothing until it is over.
(int, int) streaks(Map<DateTime, DaySummary> days, DateTime start, DateTime today) {
  var best = 0, run = 0;
  for (var d = start; !d.isAfter(today); d = plusDays(d, 1)) {
    final x = days[d];
    if (x == null) {
      run = 0;
    } else if (x.complete) {
      run++;
      if (run > best) best = run;
    } else if (!x.rest && d != today) {
      run = 0;
    }
  }
  return (run, best);
}

/// Minutes per 7-day block from the start date (the last [max] blocks), with each block's first date.
List<(DateTime, int)> weeklyMinutes(Map<DateTime, DaySummary> days, DateTime start, DateTime today, {int max = 12}) {
  final n = daysBetween(start, today) ~/ 7 + 1;
  return [
    for (var w = n > max ? n - max : 0; w < n; w++)
      (plusDays(start, w * 7), [for (var i = 0; i < 7; i++) days[plusDays(start, w * 7 + i)]?.seconds ?? 0].fold(0, (a, b) => a + b) ~/ 60)
  ];
}

Map<DateTime, DaySummary> historyFromJson(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    return {
      for (final o in jsonDecode(raw) as List)
        parseDay(o['d'])!: DaySummary(parseDay(o['d'])!, o['s'] ?? 0, o['c'] ?? 0, o['sec'] ?? 0,
            [for (final r in (o['x'] as List? ?? const [])) DayDrill(r[0], r[1], r[2], r[3] == 1, r[4])])
    };
  } catch (_) {
    return {};
  }
}

String historyToJson(Map<DateTime, DaySummary> m) {
  final list = m.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  return jsonEncode([
    for (final d in list)
      {'d': iso(d.date), 's': d.scheduled, 'c': d.done, 'sec': d.seconds,
        'x': [for (final r in d.drills) [r.name, r.minute, r.minutes, r.done ? 1 : 0, r.theme]]}
  ]);
}

/// Freezes every finished day not yet in [have], from what the app still holds in detail (the last 21 days).
Map<DateTime, DaySummary> freezeDays(Map<DateTime, DaySummary> have, AppState s, DateTime start, DateTime today) {
  var d = plusDays(today, -20);
  if (d.isBefore(start)) d = start;
  final add = <DateTime, DaySummary>{};
  for (; d.isBefore(today); d = plusDays(d, 1)) {
    if (!have.containsKey(d)) add[d] = buildDay(s, d);
  }
  return add;
}
