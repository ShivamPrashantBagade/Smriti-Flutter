import 'media.dart';
import 'models.dart';
import 'time.dart';

String daysSummary(int days) => switch (days) {
      allDays => 'Every day',
      31 => 'Mon–Fri',
      96 => 'Weekends',
      0 => 'No days',
      _ => [for (var i = 0; i < 7; i++) if (days & (1 << i) != 0) shortDays[i]].join(', '),
    };

String daysLong(int days) {
  final n = [for (var i = 0; i < 7; i++) if (days & (1 << i) != 0) longDays[i]];
  if (n.isEmpty) return 'No office days';
  if (n.length == 1) return n.first;
  return '${n.sublist(0, n.length - 1).join(', ')} and ${n.last}';
}

// ---------- modes ----------

bool weeklyIsOffice(AppState s, DateTime day) => s.office.days & dayBit(day.weekday) != 0;
DateOverride? overrideFor(AppState s, DateTime day) {
  for (final o in s.overrides) {
    if (o.date == day) return o;
  }
  return null;
}

/// Office hours for this date, or null when the whole day is Home.
(int, int)? officeWindow(AppState s, DateTime day) {
  final o = overrideFor(s, day);
  if (o != null) return o.office ? (o.start, o.end) : null;
  return weeklyIsOffice(s, day) ? (s.office.start, s.office.end) : null;
}

LiveMode liveMode(AppState s, DateTime t) {
  switch (s.prefs.mode) {
    case PracticeMode.HOME: return LiveMode.home;
    case PracticeMode.OFFICE: return LiveMode.office;
    case PracticeMode.AUTO:
      final w = officeWindow(s, dayOf(t)), m = minuteOf(t);
      return w != null && m >= w.$1 && m < w.$2 ? LiveMode.office : LiveMode.home;
  }
}

// ---------- today ----------

enum RowStatus { done, upcoming, missed, snoozed, skipped }

class TodayItem {
  const TodayItem(this.drill, this.status, this.snoozeUntil, this.partialSec);
  final Drill drill;
  final RowStatus status;
  final int snoozeUntil, partialSec;
}

class NextDrill {
  const NextDrill(this.drill, this.when, this.today);
  final Drill drill;
  final DateTime when;
  final bool today;
}

List<TodayItem> todayItems(AppState s, DateTime now) {
  final day = dayOf(now), ms = now.millisecondsSinceEpoch, min = minuteOf(now);
  final todays = [for (final c in s.completions) if (c.date == day) c];
  final done = {for (final c in todays) if (c.full) c.drillId};
  final list = [for (final d in s.drills) if (d.enabled && d.runsOn(day)) d]..sort((a, b) => a.minute.compareTo(b.minute));
  return [
    for (final d in list)
      () {
        final key = dayKey(day, d.id), snooze = s.snoozes[key] ?? 0;
        final st = done.contains(d.id) ? RowStatus.done
            : s.skips.contains(key) ? RowStatus.skipped
            : snooze > ms ? RowStatus.snoozed
            : min >= d.minute + (d.duration > 10 ? d.duration : 10) ? RowStatus.missed
            : RowStatus.upcoming;
        return TodayItem(d, st, snooze, todays.where((c) => !c.full && c.drillId == d.id).fold(0, (n, c) => n + c.seconds));
      }()
  ];
}

NextDrill? nextDrill(AppState s, DateTime now) {
  final day = dayOf(now), minuteNow = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  NextDrill? best;
  for (final i in todayItems(s, now)) {
    if (i.status != RowStatus.upcoming && i.status != RowStatus.snoozed) continue;
    final t = i.status == RowStatus.snoozed ? fromMs(i.snoozeUntil) : at(day, i.drill.minute);
    if (t.isBefore(minuteNow)) continue;
    if (best == null || t.isBefore(best.when)) best = NextDrill(i.drill, t, true);
  }
  if (best != null) return best;
  for (var i = 1; i <= 7; i++) {
    final d = plusDays(day, i);
    final list = [for (final x in s.drills) if (x.enabled && x.runsOn(d)) x]..sort((a, b) => a.minute.compareTo(b.minute));
    if (list.isNotEmpty) return NextDrill(list.first, at(d, list.first.minute), false);
  }
  return null;
}

String nextEyebrow(NextDrill n, DateTime now) {
  final t = fmtClock(n.when), days = daysBetween(dayOf(now), dayOf(n.when));
  if (n.today) return 'Next · $t';
  return days == 1 ? 'Tomorrow · $t' : '${shortDays[n.when.weekday - 1]} · $t';
}

/// The next time a drill rings after [after], or null.
DateTime? nextTime(Drill d, DateTime after) {
  for (var i = 0; i <= 7; i++) {
    final day = plusDays(dayOf(after), i);
    if (!d.runsOn(day)) continue;
    final t = at(day, d.minute);
    if (t.isAfter(after)) return t;
  }
  return null;
}

int totalCount(AppState s) => s.archivedCount + s.completions.where((c) => c.full).length;
int totalSeconds(AppState s) => s.archivedSeconds + s.completions.fold(0, (n, c) => n + c.seconds);

// ---------- Smriti Bells ----------

/// The next bell strictly after [from], skipping quiet hours; null when bells are off.
DateTime? nextBell(BellPrefs b, DateTime from) {
  if (!b.enabled) return null;
  final step = b.interval.clamp(10, 720);
  var day = dayOf(from), m = minuteOf(from) + 1;
  for (var i = 0; i < 4000; i++) {
    final slot = (m + step - 1) ~/ step * step;
    if (slot >= 1440) {
      day = plusDays(day, 1);
      m = 0;
    } else if (b.inQuiet(slot)) {
      m = slot + 1;
    } else {
      return at(day, slot);
    }
  }
  return null;
}

int bellTotalMs(BellPrefs b) => bellOf(b.sound).lengthMs * b.rings + b.gap * 1000 * (b.rings - 1);

// ---------- widget and teaching ----------

enum Mood { radiant, peaceful, nudge, waiting, sad }

class WidgetUi {
  const WidgetUi(this.mood, this.status, this.chip, this.target, this.inProgress);
  final Mood mood;
  final String status, chip;
  final Drill? target;
  final bool inProgress;
}

/// The yogi's mood and words, driven only by today's drills.
WidgetUi widgetState(AppState s, DateTime now) {
  final items = todayItems(s, now), day = dayOf(now), total = items.length;
  final done = items.where((i) => i.status == RowStatus.done).length;
  if (s.masterOff?.isOff(now.millisecondsSinceEpoch) == true) {
    return const WidgetUi(Mood.peaceful, 'स्मृति अभी बंद है', 'Smriti is off', null, false);
  }
  bool waits(TodayItem i) => i.status == RowStatus.missed || i.status == RowStatus.skipped;
  final open = items.where(waits).toList(), next = nextDrill(s, now);
  final past = items.where((i) => i.status == RowStatus.done || waits(i)).toList();
  var run = 0;
  while (run < past.length && waits(past[past.length - 1 - run])) {
    run++;
  }
  var last = 0;
  for (final c in s.completions) {
    if (c.date == day && c.atMs > last) last = c.atMs;
  }
  if (run > 0 && last > at(day, past.last.drill.minute).millisecondsSinceEpoch) run = 0;
  final mood = total > 0 && done == total ? Mood.radiant : run >= 2 ? Mood.sad : open.length >= 2 ? Mood.waiting : open.length == 1 ? Mood.nudge : Mood.peaceful;
  final active = s.drill(s.active?.drillId), nextToday = next?.today == true ? next : null;
  final status = switch (mood) {
    Mood.radiant => 'आज की सब ड्रिल सम्पन्न',
    Mood.sad => '$run ड्रिल लगातार छूटीं — अभी करें',
    Mood.waiting || Mood.nudge => '${open.length} ड्रिल इंतज़ार में',
    Mood.peaceful => total == 0 ? 'आज कोई ड्रिल नहीं' : nextToday != null ? '$done/$total आज · अगली ${fmtClock(nextToday.when)}' : '$done/$total आज',
  };
  final chip = active != null ? '▶ Drill in progress'
      : open.isNotEmpty ? '▶ Start now'
      : nextToday != null ? '▶ Next drill ${fmtClock(nextToday.when)}'
      : next != null ? '▶ ${daysBetween(day, dayOf(next.when)) == 1 ? 'Tomorrow' : shortDays[next.when.weekday - 1]} ${fmtClock(next.when)}'
      : s.drills.every((d) => !d.enabled) ? '▶ Choose drills' : '▶ Open SMRITI';
  return WidgetUi(mood, status, chip, active ?? (open.isNotEmpty ? open.first.drill : nextToday?.drill), active != null);
}

// ---------- schedule words ----------

String dayWord(DateTime d, DateTime today) => d == today ? 'today' : d == plusDays(today, 1) ? 'tomorrow' : dayDMon(d);
String repeatText(Drill d, DateTime today) => d.once != null ? 'Once · ${dayWord(d.once!, today)}' : daysSummary(d.days);

/// "6:30 AM daily", "7:00 PM · Mon–Fri", "6:30 AM · once today"
String scheduleChip(Drill d, DateTime today) {
  final t = fmtTime(d.minute);
  if (d.once != null) return '$t · once ${dayWord(d.once!, today)}';
  return d.days == allDays ? '$t daily' : '$t · ${daysSummary(d.days)}';
}

String savedText(String name, int minute, int days, DateTime? once, DateTime today) {
  final t = fmtTime(minute);
  if (once != null) return '$name set for $t, once ${dayWord(once, today)}';
  return days == allDays || days == 0 ? '$name set for $t daily' : '$name set for $t on ${daysSummary(days)}';
}

/// Repeat "Once": today if the time is still ahead, else tomorrow.
DateTime onceDate(int minute, DateTime now) => minute > minuteOf(now) ? dayOf(now) : plusDays(dayOf(now), 1);

/// When an unanswered reminder screen closes by itself: 5 minutes before the next drill of the day, or once its own time has
/// passed (its length + 20 min). It always stays at least a minute.
int reminderClosesAt(AppState s, Drill d, int shownAt) {
  final t = fromMs(shownAt), day = dayOf(t);
  DateTime? next;
  for (final o in s.drills) {
    if (o.id == d.id || !o.enabled || !o.runsOn(day)) continue;
    final x = at(day, o.minute);
    if (x.isAfter(t) && (next == null || x.isBefore(next))) next = x;
  }
  final limit = next != null ? next.millisecondsSinceEpoch - 5 * 60000 : shownAt + (d.duration + 20) * 60000;
  return limit > shownAt + 60000 ? limit : shownAt + 60000;
}
