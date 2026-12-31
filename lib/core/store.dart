import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../data/catalogue.dart';
import '../data/history.dart';
import '../data/logic.dart';
import '../data/master_off.dart';
import '../data/models.dart';
import '../data/plan.dart';
import '../data/time.dart';
import 'content.dart';
import 'i18n.dart';
import 'native.dart';

/// The app's one store. Screens listen to it; every change is saved by the phone side, which then brings alarms, bells,
/// notifications and widgets in step (Android: Effects in Bridge.kt; iPhone: the plan from data/plan.dart).
class Store extends ChangeNotifier {
  AppState _s = const AppState();
  AppState get s => _s;
  Map<DateTime, DaySummary> history = {};
  Perms perms = const Perms();
  /// The Android version (API level).
  int sdk = 99;
  bool ios = false, reducedMotion = false, crashWaiting = false;
  String version = '1.0', maker = '';
  List<String> tips = [];
  String? route;
  Map? drillArgs;
  DateTime? _installed;

  /// Short in-app messages ("Smriti is on again 🙏").
  final message = ValueNotifier<String?>(null);

  Future<void> load(AssetBundle bundle) async {
    Native.init();
    final m = await Native.call<Map>('load') ?? const {};
    await Future.wait([I18n.load(bundle), Content.load(bundle)]);
    apply(m);
    Native.on('state', (a) => _receive(a as String));
    Native.on('perms', (a) => _setPerms(Perms.from(a as Map)));
  }

  void apply(Map m) {
    ios = m['platform'] == 'ios';
    sdk = m['sdk'] ?? 99;
    version = m['version'] ?? version;
    maker = m['maker'] ?? '';
    tips = [for (final t in (m['tips'] as List? ?? const [])) t as String];
    route = m['route'];
    drillArgs = m['drill'];
    reducedMotion = m['reducedMotion'] ?? false;
    crashWaiting = m['crash'] ?? false;
    perms = Perms.from(m['perms']);
    _installed = parseDay(m['installed']);
    history = historyFromJson(m['history']);
    final raw = m['state'] as String?;
    AppState? st;
    if (raw != null && raw.isNotEmpty) {
      try {
        st = AppState.fromJson(jsonDecode(raw));
      } catch (_) {}
    }
    _set(compact(st ?? AppState(drills: starterDrills()), Clock.now()));
    if (_s.journeyStart == null) {
      final t = Clock.today(), i = _installed;
      update((s) => s.copyWith(journeyStart: i != null && i.isBefore(t) ? i : t));
    }
    if (ios) {
      for (final a in (m['pending'] as List? ?? const [])) {
        noteAction(a as Map);
      }
      tidy();
    }
  }

  void _set(AppState n) {
    _s = n;
    I18n.lang = n.prefs.language;
    Native.hapticsOn = n.prefs.haptics;
    // Screens change exactly when a scheduled Master Off starts or ends.
    _offTimer?.cancel();
    final m = n.masterOff, now = Clock.ms();
    final due = [if (m != null) m.start, if (m != null) m.end].where((t) => t > now);
    if (due.isNotEmpty) {
      final wait = due.reduce((a, b) => a < b ? a : b) - now + 100;
      if (wait < 86400000) _offTimer = Timer(Duration(milliseconds: wait), notifyListeners);
    }
  }

  Timer? _offTimer;
  @override
  void dispose() {
    _offTimer?.cancel();
    _planTimer?.cancel();
    super.dispose();
  }

  void _receive(String json) {
    _set(AppState.fromJson(jsonDecode(json)));
    notifyListeners();
  }

  void update(AppState Function(AppState) f) {
    _set(compact(f(_s), Clock.now()));
    Native.call('setState', jsonEncode(_s.toJson()));
    if (ios) sendPlan();
    notifyListeners();
  }

  void prefs(Prefs Function(Prefs) f) => update((s) => s.copyWith(prefs: f(s.prefs)));
  void bells(BellPrefs Function(BellPrefs) f) => update((s) => s.copyWith(bells: f(s.bells)));

  void _setPerms(Perms p) {
    if (p == perms) return;
    perms = p;
    notifyListeners();
  }

  Future<void> refreshPerms() async {
    final m = await Native.call<Map>('perms');
    if (m != null) _setPerms(Perms.from(m));
  }

  /// The app came to the front: permissions may have changed, a day may have passed, a Master Off may have ended.
  Future<void> resumed() async {
    await refreshPerms();
    if (ios) {
      final pending = await Native.call<List>('pending') ?? const [];
      for (final a in pending) {
        noteAction(a as Map);
      }
      tidy();
    } else {
      final h = await Native.call<String>('history');
      if (h != null && h.isNotEmpty) history = historyFromJson(h);
    }
    notifyListeners();
  }

  // ---------- iPhone only: what Android's receivers do ----------

  Timer? _planTimer;
  bool _planDue = false;

  /// Several changes in a row become one plan; leaving the app sends it at once.
  void sendPlan() {
    _planDue = true;
    _planTimer ??= Timer(const Duration(milliseconds: 300), flushPlan);
  }

  void flushPlan() {
    _planTimer?.cancel();
    _planTimer = null;
    if (_planDue) _sendPlan();
    _planDue = false;
  }

  void _sendPlan() => Native.call('plan', jsonEncode({
        'notes': [for (final n in buildPlan(_s, Clock.now(), days: 10, bellLine: Content.bellLine)) n.toJson()],
        'gap': _s.bells.gap,
        'labels': {for (final e in {'begin': 'Begin', 'snooze': 'In 10 min', 'cancel': 'Cancel', 'open': 'Open Smriti'}.entries) e.key: tr(e.value),
          'turnOn': lt('Turn on now'), 'keepOff': lt('Keep off'), 'cancelOff': lt('Cancel'), 'change': lt('Change'),
          'moreTitle': tr('Open Smriti'), 'moreBody': tr('Open Smriti once, so your next reminders can be set.')},
        'widget': _widgetData(),
      }));

  /// The yogi's mood and words at each moment they can change, for two days ahead.
  Map<String, Object?> _widgetData() {
    final now = Clock.now(), today = dayOf(now), times = <DateTime>{now};
    for (var i = 0; i <= 2; i++) {
      final day = plusDays(today, i);
      times.add(at(day, 0));
      for (final d in _s.drills) {
        if (d.enabled && d.runsOn(day)) times.addAll([at(day, d.minute + 1), at(day, d.minute).add(Duration(minutes: d.duration > 10 ? d.duration : 10))]);
      }
    }
    final m = _s.masterOff;
    if (m != null) times.addAll([fromMs(m.start), if (m.end != 0) fromMs(m.end)]);
    final list = [for (final t in times) if (!t.isBefore(now)) t]..sort();
    return {
      'lang': _s.prefs.language,
      'labels': {'teaching': _s.prefs.language == 'hi' ? 'बापदादा की शिक्षा' : tr("BapDada's teaching"),
        for (final p in ['AMRIT VELA', 'MORNING', 'MIDDAY', 'AFTERNOON', 'EVENING', 'NIGHT']) p: tr('MURLI POINT · $p')},
      'moments': [for (final t in list) () {
        final w = widgetState(_s, t);
        return {'at': t.millisecondsSinceEpoch, 'mood': w.mood.name, 'status': tr(w.status), 'chip': tr(w.chip), 'target': w.target?.id ?? ''};
      }()],
    };
  }

  /// A button on a notification, pressed while the app was closed.
  void noteAction(Map a) {
    final id = a['drill'] as String? ?? '', t = (a['at'] as num?)?.toInt() ?? Clock.ms();
    switch (a['action']) {
      case 'snooze':
        update((s) => s.copyWith(snoozes: {...s.snoozes, dayKey(dayOf(fromMs(t)), id): t + 600000}));
      case 'cancel':
        update((s) => s.copyWith(skips: {...s.skips, dayKey(dayOf(fromMs(t)), id)}));
      case 'turnOn':
        turnOn(quiet: true);
      case 'cancelOff':
        cancelScheduled();
    }
  }

  void tidy() {
    final now = Clock.now(), m = _s.masterOff, start = _s.journeyStart;
    if (m != null && m.hasEnded(now.millisecondsSinceEpoch)) update((s) => s.copyWith(clearMasterOff: true));
    if (start != null) {
      final add = freezeDays(history, _s, start, dayOf(now));
      if (add.isNotEmpty) {
        history = {...history, ...add};
        Native.call('saveHistory', historyToJson(history));
      }
    }
    update((s) => s);
  }

  // ---------- drills ----------

  /// A drill by id: one in My drills, or a Discover drill being tried once.
  Drill? find(String? id) {
    if (id == null) return null;
    if (id.startsWith(tryPrefix)) return Content.drills[id.substring(tryPrefix.length)]?.toDrill(id);
    return _s.drill(id);
  }

  void saveDrill(Drill d) => update((s) =>
      s.copyWith(drills: s.drill(d.id) != null ? [for (final x in s.drills) x.id == d.id ? d : x] : [...s.drills, d]));
  void setEnabled(String id, bool on) => saveDrill(_s.drill(id)!.copyWith(enabled: on));
  void deleteDrill(String id) => update((s) => s.copyWith(drills: [for (final d in s.drills) if (d.id != id) d]));
  void setSchedule(String id, int minute, int days, DateTime? once) => saveDrill(_s.drill(id)!.copyWith(
      minute: minute, days: days == 0 ? allDays : days, once: once, clearOnce: once == null, fullScreen: true, scheduled: true, enabled: true));
  void unschedule(String id) => saveDrill(_s.drill(id)!.copyWith(scheduled: false, clearOnce: true));
  String addFromCatalogue(CatalogueDrill c) {
    for (final d in _s.drills) {
      if (d.source == c.id) return d.id;
    }
    final d = c.toDrill();
    update((s) => s.copyWith(drills: [...s.drills, d]));
    return d.id;
  }

  void restoreStarters() => update((s) => s.copyWith(drills: starterDrills()));
  void markDiscoverSeen() {
    if (_s.discoverSeen < Content.latestRelease) update((s) => s.copyWith(discoverSeen: Content.latestRelease));
  }

  /// End of onboarding: the starter drills the user switched off are left out of My drills.
  void finishOnboarding() => update((s) => s.copyWith(
      drills: [for (final d in s.drills) if (d.enabled || !d.id.startsWith('seed-')) d], prefs: s.prefs.copyWith(onboarded: true)));

  // ---------- the drill itself ----------

  void snooze(String id, [int minutes = 10]) => update((s) =>
      s.copyWith(snoozes: {...s.snoozes, dayKey(Clock.today(), id): Clock.ms() + minutes * 60000}));

  void skipToday(String id) {
    final k = dayKey(Clock.today(), id);
    update((s) => s.copyWith(skips: {...s.skips, k}, snoozes: {...s.snoozes}..remove(k)));
  }

  void startSession(Drill d, bool office) => update((s) {
        final now = Clock.ms(), p = s.active;
        var comps = s.completions;
        // A different drill was still running: keep the time it had.
        if (p != null && p.drillId != d.id) {
          final sec = p.elapsedMs(now) ~/ 1000, need = find(p.drillId)?.completeAfterSec;
          if (sec >= 60) comps = [...comps, Completion(p.drillId, Clock.today(), sec, now, full: need != null && sec >= need)];
        }
        return s.copyWith(completions: comps, active: ActiveSession(drillId: d.id, startedAt: now, office: office),
            snoozes: {...s.snoozes}..remove(dayKey(Clock.today(), d.id)));
      });

  void pause() {
    final a = _s.active;
    if (a != null && !a.isPaused) update((s) => s.copyWith(active: a.copyWith(pausedAt: Clock.ms())));
  }

  void resume() {
    final a = _s.active;
    if (a != null && a.isPaused) {
      update((s) => s.copyWith(active: a.copyWith(pausedTotal: a.pausedTotal + Clock.ms() - a.pausedAt, pausedAt: 0)));
    }
  }

  void completeSession(String id, int seconds, {bool full = true}) => update((s) => s.copyWith(clearActive: true,
      completions: [...s.completions, Completion(id, Clock.today(), seconds, Clock.ms(), full: full)],
      snoozes: full ? ({...s.snoozes}..remove(dayKey(Clock.today(), id))) : s.snoozes));
  void abandonSession() => update((s) => s.copyWith(clearActive: true));

  // ---------- Master Off ----------

  void saveMasterOff(int? startAt, int endAt, String reason) {
    final now = Clock.ms(), old = _s.masterOff;
    final start = startAt != null && startAt > now ? startAt : old != null && old.isOff(now) ? old.start : now;
    update((s) => s.copyWith(masterOff: MasterOff(start: start, end: endAt, reason: reason, handled: now)));
    message.value = old != null ? lt('Master Off updated')
        : start > now ? lt('Master Off scheduled from {1}', whenText(start))
        : endAt != 0 ? lt('Smriti is off until {1}', whenText(endAt)) : lt('Smriti is off until you turn it back on');
  }

  void turnOn({bool quiet = false}) {
    if (_s.masterOff == null) return;
    update((s) => s.copyWith(clearMasterOff: true));
    if (!quiet) message.value = lt('Smriti is on again 🙏');
  }

  void cancelScheduled() {
    if (_s.masterOff?.isScheduled(Clock.ms()) != true) return;
    update((s) => s.copyWith(clearMasterOff: true));
    message.value = lt('Scheduled Master Off cancelled');
  }

  // ---------- Journey ----------

  DateTime get start => _s.journeyStart ?? Clock.today();
  DaySummary? day(DateTime d) {
    final today = Clock.today();
    if (d.isAfter(today)) return null;
    if (d == today) return buildDay(_s, d);
    return history[d] ?? (!d.isBefore(plusDays(today, -20)) && !d.isBefore(start) ? buildDay(_s, d) : null);
  }

  Map<DateTime, DaySummary> get allDaysWithToday => {...history, Clock.today(): buildDay(_s, Clock.today())};
}

/// The store, for widgets: `Store s = context.store` rebuilds the widget whenever the data changes.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);
}

extension StoreContext on BuildContext {
  Store get store => dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  Store get readStore => getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
