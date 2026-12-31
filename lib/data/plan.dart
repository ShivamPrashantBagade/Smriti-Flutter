import '../core/i18n.dart';
import 'logic.dart';
import 'master_off.dart';
import 'models.dart';
import 'time.dart';

/// One notification the iPhone should show. iOS runs no app code at drill time, so everything is worked out ahead here.
class PlannedNote {
  const PlannedNote(this.id, this.atMs, this.kind, this.title, this.body, {this.drillId = '', this.sound = '', this.rings = 1, this.actions = const []});
  final String id, kind, title, body, drillId, sound;
  final int atMs, rings;
  final List<String> actions;
  Map<String, Object> toJson() => {'id': id, 'at': atMs, 'kind': kind, 'title': title, 'body': body, 'drill': drillId, 'sound': sound, 'rings': rings, 'actions': actions};
}

/// iOS notification sounds may last at most 30 seconds: how many whole rings fit.
int iosRings(BellPrefs b, int wanted) {
  final len = bellOfMs(b), gap = b.gap * 1000;
  var n = wanted;
  while (n > 1 && len * n + gap * (n - 1) > 29500) {
    n--;
  }
  return n;
}

int bellOfMs(BellPrefs b) => bellTotalMs(b.copyWith(rings: 1));

/// Everything due in the next [days] days, in time order: drill reminders, snoozes, bells and Master Off messages, following the
/// same rules the Android app applies at each alarm (modes, quiet hours, Master Off, drills before bells, done and cancelled drills).
List<PlannedNote> buildPlan(AppState s, DateTime now, {int days = 14, String Function(int slot)? bellLine}) {
  final out = <PlannedNote>[];
  final ms = now.millisecondsSinceEpoch, until = now.add(Duration(days: days)), today = dayOf(now);
  if (!s.prefs.onboarded) return out;
  bool off(int t) => s.masterOff?.isOff(t) ?? false;
  final drillTimes = <int>[];

  if (s.prefs.remindersOn) {
    final doneToday = {for (final c in s.completions) if (c.full && c.date == today) c.drillId};
    void add(Drill d, DateTime t, bool snooze) {
      final a = t.millisecondsSinceEpoch;
      if (!t.isAfter(now) || off(a)) return;
      drillTimes.add(a);
      final office = liveMode(s, t) == LiveMode.office;
      out.add(PlannedNote('${snooze ? 'snooze' : 'drill'}|${iso(dayOf(t))}|${d.id}', a, 'drill', tr('${d.name} · ${d.duration} min'),
          tr(d.message.isNotEmpty ? d.message : d.line.isNotEmpty ? d.line : 'A moment for remembrance'),
          drillId: d.id, sound: s.prefs.sound ? s.prefs.notifSound : '', actions: ['begin', 'snooze', 'cancel', if (office) 'office']));
    }
    for (final d in s.drills) {
      if (!d.enabled || !d.scheduled) continue;
      for (var i = 0; i <= days; i++) {
        final day = plusDays(today, i);
        if (!d.runsOn(day) || (i == 0 && (doneToday.contains(d.id) || s.skips.contains(dayKey(day, d.id))))) continue;
        add(d, at(day, d.minute), false);
      }
    }
    s.snoozes.forEach((k, t) {
      final d = s.drill(k.substring(k.indexOf('|') + 1));
      if (d != null && t > ms) add(d, fromMs(t), true);
    });
  }

  if (s.bells.enabled) {
    for (var t = nextBell(s.bells, now), n = 0; t != null && t.isBefore(until) && n < 1400; t = nextBell(s.bells, t), n++) {
      final a = t.millisecondsSinceEpoch;
      if (off(a)) continue;
      final rings = iosRings(s.bells, liveMode(s, t) == LiveMode.office ? 1 : s.bells.rings);
      final len = bellTotalMs(s.bells.copyWith(rings: rings));
      // Drills come first: a bell keeps quiet when a drill is due around it.
      if (drillTimes.any((d) => d >= a - 90000 && d <= a + len + 30000)) continue;
      out.add(PlannedNote('bell|$a', a, 'bell', tr('Smriti Bell'), bellLine?.call(a ~/ 60000) ?? 'मैं शान्त आत्मा हूँ', sound: s.bells.sound, rings: rings));
    }
  }

  final m = s.masterOff;
  if (m != null) {
    final after = m.handled > ms ? m.handled : ms;
    for (final (t, e) in masterOffEvents(m, until.millisecondsSinceEpoch)) {
      if (t <= after) continue;
      final (title, body, actions) = offMessage(s, m, e, fromMs(t));
      out.add(PlannedNote('off|$t', t, 'off', title, body, actions: actions));
    }
  }
  return out..sort((a, b) => a.atMs.compareTo(b.atMs));
}
