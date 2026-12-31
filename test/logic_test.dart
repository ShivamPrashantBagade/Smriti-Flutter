import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/data/catalogue.dart';
import 'package:smriti/data/history.dart';
import 'package:smriti/data/logic.dart';
import 'package:smriti/data/master_off.dart';
import 'package:smriti/data/models.dart';
import 'package:smriti/data/plan.dart';
import 'package:smriti/data/time.dart';

final now = DateTime(2026, 12, 30, 12, 40); // a Wednesday
final today = dayOf(now);
AppState base([Prefs p = const Prefs(onboarded: true)]) => AppState(drills: starterDrills(), prefs: p);

void main() {
  test('the saved document keeps its shape', () {
    final s = base().copyWith(skips: {dayKey(today, 'seed-sakash')}, snoozes: {dayKey(today, 'x'): 5}, journeyStart: today, masterOff: const MasterOff(start: 9, end: 20, reason: 'travel', handled: 3),
        active: const ActiveSession(drillId: 'seed-sakash', startedAt: 7), completions: [Completion('seed-sakash', today, 240, 99)], overrides: [DateOverride(today, true, 600, 700)]);
    final once = jsonEncode(s.toJson()), twice = jsonEncode(AppState.fromJson(jsonDecode(once)).toJson());
    expect(twice, once);
    expect(s.toJson()['v'], 11);
  });

  test('modes follow office days, hours and single-date changes', () {
    final s = base(const Prefs(onboarded: true, mode: PracticeMode.AUTO));
    expect(liveMode(s, now), LiveMode.office);                                 // Wednesday 12:40
    expect(liveMode(s, DateTime(2026, 12, 30, 19)), LiveMode.home);            // after hours
    expect(liveMode(s, DateTime(2026, 12, 29, 12)), LiveMode.home);            // Tuesday
    expect(liveMode(s.copyWith(overrides: [DateOverride(today, false, 570, 1110)]), now), LiveMode.home);
  });

  test('today: missed, done, next', () {
    final s = base().copyWith(completions: [Completion('seed-panch-am', today, 300, 1)]);
    final i = todayItems(s, now);
    expect(i[0].status, RowStatus.done);
    expect(i[1].status, RowStatus.missed);
    expect(nextDrill(s, now)!.drill.id, 'seed-paramdham');
    expect(nextEyebrow(nextDrill(s, now)!, now), 'Next · 1:15 PM');
    expect(nextDrill(s, DateTime(2026, 12, 30, 22))!.today, false);
  });

  test('bells line up with the clock and keep quiet at night', () {
    const b = BellPrefs(enabled: true);
    expect(nextBell(b, now), DateTime(2026, 12, 30, 13));
    expect(nextBell(b, DateTime(2026, 12, 30, 20, 30)), DateTime(2026, 12, 31, 9));   // 9 PM – 9 AM is quiet
    expect(nextBell(b.copyWith(interval: 90, quiet: false), now), DateTime(2026, 12, 30, 13, 30));
  });

  test('an unanswered reminder closes 5 minutes before the next drill', () {
    final s = base(), d = s.drill('seed-soul-noon')!, at = DateTime(2026, 12, 30, 12, 15).millisecondsSinceEpoch;
    expect(fromMs(reminderClosesAt(s, d, at)), DateTime(2026, 12, 30, 13, 10));
  });

  test('streaks: a rest day neither breaks nor adds, today is still open', () {
    DaySummary d(int n, int sched, int done) => DaySummary(plusDays(today, n), sched, done, 0, const []);
    final m = {for (final x in [d(-4, 2, 2), d(-3, 0, 0), d(-2, 2, 2), d(-1, 2, 2), d(0, 2, 1)]) x.date: x};
    expect(streaks(m, plusDays(today, -4), today), (3, 3));
    m[plusDays(today, -1)] = d(-1, 2, 1);
    expect(streaks(m, plusDays(today, -4), today), (0, 2));
    expect(historyFromJson(historyToJson(m)).length, 5);
  });

  group('iPhone reminder plan', () {
    test('drills in order, only what is still to come', () {
      final p = buildPlan(base(), now, days: 2);
      expect(p.first.id, 'drill|2026-12-30|seed-paramdham');
      expect(p.where((n) => n.kind == 'drill').length, 6 + 8 + 8);
      expect(p.first.sound, 'ns1');
    });
    test('done and cancelled drills stay quiet today, a snooze rings', () {
      final at10 = now.add(const Duration(minutes: 10)).millisecondsSinceEpoch;
      final s = base().copyWith(completions: [Completion('seed-paramdham', today, 180, 1)], skips: {dayKey(today, 'seed-sakash')}, snoozes: {dayKey(today, 'seed-soul-noon'): at10});
      final p = buildPlan(s, now, days: 0);
      expect(p.first.id, 'snooze|2026-12-30|seed-soul-noon');
      expect(p.any((n) => n.drillId == 'seed-paramdham' || n.drillId == 'seed-sakash'), false);
    });
    test('bells give way to drills, ring once in Office mode and fit in 30 seconds', () {
      final drill = starterDrills().first.copyWith(minute: 14 * 60);
      final s = AppState(drills: [drill], prefs: const Prefs(onboarded: true, mode: PracticeMode.AUTO), bells: const BellPrefs(enabled: true, rings: 10));
      final bells = [for (final n in buildPlan(s, now, days: 1)) if (n.kind == 'bell') n];
      expect(bells.any((n) => fromMs(n.atMs) == DateTime(2026, 12, 30, 14)), false);
      expect(bells.firstWhere((n) => fromMs(n.atMs).hour == 13).rings, 1);
      expect(bells.firstWhere((n) => fromMs(n.atMs).hour == 19).rings, 3);
    });
    test('Master Off: nothing rings while off, its own messages do', () {
      final start = now.millisecondsSinceEpoch, end = DateTime(2026, 12, 31, 14).millisecondsSinceEpoch;
      final p = buildPlan(base().copyWith(masterOff: MasterOff(start: start, end: end, handled: start), bells: const BellPrefs(enabled: true)), now, days: 1);
      expect(p.where((n) => n.kind != 'off' && n.atMs < end), isEmpty);
      expect([for (final n in p) if (n.kind == 'off') n.title], ['Smriti turns back on tomorrow at 2:00 PM 🙏', 'Welcome back 🙏']);
    });
    test('reminders off or not set up: no drill notifications', () {
      expect(buildPlan(base(const Prefs()), now), isEmpty);
      expect(buildPlan(base(const Prefs(onboarded: true, remindersOn: false)), now), isEmpty);
    });
  });

  test('open-ended Master Off checks in after 3 days, 7 days, then weekly, never at night', () {
    final e = masterOffEvents(MasterOff(start: DateTime(2026, 12, 30, 23).millisecondsSinceEpoch), DateTime(2027, 1, 20).millisecondsSinceEpoch);
    expect(fromMs(e.firstWhere((x) => x.$2 == OffEvent.check3).$1), DateTime(2027, 1, 3, 10));
    expect(e.where((x) => x.$2 == OffEvent.checkWeek).length, greaterThanOrEqualTo(1));
  });

  test('a drill paused for over an hour is closed and keeps its minutes', () {
    final start = now.millisecondsSinceEpoch - 2 * 3600000;
    final s = compact(base().copyWith(active: ActiveSession(drillId: 'seed-panch-am', startedAt: start, pausedAt: start + 250000)), now);
    expect(s.active, null);
    expect(s.completions.single.full, true);
  });

  test('the iPhone widgets hold identical copies of the shared texts and pictures', () {
    void same(String a, String b) => expect(File(a).readAsBytesSync(), File(b).readAsBytesSync(), reason: b);
    same('assets/widget/drill_points_hi.json', 'ios/SmritiWidgets/drill_points_hi.json');
    for (final m in Mood.values) {
      same('assets/yogi/${m.name}.webp', 'ios/SmritiWidgets/${m.name}.webp');
    }
  });
}
