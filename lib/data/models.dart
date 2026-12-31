import 'time.dart';

/// The app's data, as one JSON document in the same format as the Android app's smriti.json (version 11).
const allDays = 127;
const completeFraction = 0.8;
int dayBit(int weekday) => 1 << (weekday - 1);

T _enum<T extends Enum>(List<T> all, Object? name, T or) => all.firstWhere((e) => e.name == name, orElse: () => or);

// The names below are written into the saved file, so they keep the Android app's spelling.
// ignore_for_file: constant_identifier_names
enum Category { MEDITATION, PEACE, SWAROOP, SAKAASH, REFLECTION, OTHER }

/// What the user chose. AUTO follows the office days.
enum PracticeMode { HOME, OFFICE, AUTO }

enum LiveMode { home, office }

enum Appearance {
  SYSTEM('Follows system'),
  LIGHT('Dawn (light)'),
  DARK('Night (dark)');

  const Appearance(this.label);
  final String label;
}

class Drill {
  const Drill({required this.id, required this.name, required this.minute, required this.duration, this.category = Category.MEDITATION,
    this.message = '', required this.theme, this.days = allDays, this.enabled = true, this.music = 'none', this.scheduled = true,
    this.once, this.fullScreen = true, this.source = '', this.line = '', this.tod = ''});

  final String id, name, message, theme, music, source, line, tod;

  /// Minutes from midnight.
  final int minute;

  /// Minutes.
  final int duration;
  final int days;
  final Category category;
  final bool enabled, scheduled, fullScreen;

  /// Repeat "Once": the single date it rings; null = repeats on [days].
  final DateTime? once;

  /// Seconds after which an ended session counts as a completed drill (80% of the time).
  int get completeAfterSec => (duration * 60 * completeFraction).toInt();
  bool runsOn(DateTime day) => scheduled && (once != null ? once == day : days & dayBit(day.weekday) != 0);

  Drill copyWith({String? id, String? name, int? minute, int? duration, Category? category, String? theme, int? days, bool? enabled,
    String? music, bool? scheduled, DateTime? once, bool clearOnce = false, bool? fullScreen, String? source}) =>
      Drill(id: id ?? this.id, name: name ?? this.name, minute: minute ?? this.minute, duration: duration ?? this.duration,
          category: category ?? this.category, message: message, theme: theme ?? this.theme, days: days ?? this.days,
          enabled: enabled ?? this.enabled, music: music ?? this.music, scheduled: scheduled ?? this.scheduled,
          once: clearOnce ? null : once ?? this.once, fullScreen: fullScreen ?? this.fullScreen, source: source ?? this.source,
          line: line, tod: tod);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'hour': minute ~/ 60, 'minute': minute % 60, 'dur': duration,
    'cat': category.name, 'msg': message, 'theme': theme, 'days': days, 'on': enabled, 'music': music, 'sched': scheduled,
    if (once != null) 'once': iso(once!), 'fs': fullScreen, 'src': source, 'line': line, 'tod': tod};

  factory Drill.fromJson(Map<String, dynamic> o) => Drill(id: o['id'], name: o['name'] ?? '',
      minute: (o['hour'] ?? 7) * 60 + (o['minute'] ?? 0) as int, duration: o['dur'] ?? 12,
      category: _enum(Category.values, o['cat'], Category.OTHER), message: o['msg'] ?? '', theme: o['theme'] ?? 'supremesoul',
      days: o['days'] ?? allDays, enabled: o['on'] ?? true, music: o['music'] ?? 'none', scheduled: o['sched'] ?? true,
      once: parseDay(o['once']), fullScreen: o['fs'] ?? true, source: o['src'] ?? '', line: o['line'] ?? '', tod: o['tod'] ?? '');
}

class OfficeSchedule {
  const OfficeSchedule({this.days = 0x0D, this.start = 570, this.end = 1110});   // Mon, Wed, Thu · 9:30 AM – 6:30 PM
  final int days, start, end;
  OfficeSchedule copyWith({int? days, int? start, int? end}) =>
      OfficeSchedule(days: days ?? this.days, start: start ?? this.start, end: end ?? this.end);
}

/// A single-date change: a holiday, leave, or an extra office day.
class DateOverride {
  const DateOverride(this.date, this.office, this.start, this.end);
  final DateTime date;
  final bool office;
  final int start, end;
}

class Prefs {
  const Prefs({this.onboarded = false, this.mode = PracticeMode.HOME, this.defaultDuration = 5, this.remindersOn = true,
    this.vibration = true, this.sound = true, this.appearance = Appearance.SYSTEM, this.fullScreen = true,
    this.directDismissed = false, this.haptics = true, this.language = 'en', this.languageChosen = false,
    this.notifSound = 'ns1', this.shareName = ''});
  final bool onboarded, remindersOn, vibration, sound, fullScreen, directDismissed, haptics, languageChosen;
  final PracticeMode mode;
  final int defaultDuration;
  final Appearance appearance;
  final String language, notifSound, shareName;

  Prefs copyWith({bool? onboarded, PracticeMode? mode, int? defaultDuration, bool? remindersOn, bool? vibration, bool? sound,
    Appearance? appearance, bool? fullScreen, bool? directDismissed, bool? haptics, String? language, bool? languageChosen,
    String? notifSound, String? shareName}) =>
      Prefs(onboarded: onboarded ?? this.onboarded, mode: mode ?? this.mode, defaultDuration: defaultDuration ?? this.defaultDuration,
          remindersOn: remindersOn ?? this.remindersOn, vibration: vibration ?? this.vibration, sound: sound ?? this.sound,
          appearance: appearance ?? this.appearance, fullScreen: fullScreen ?? this.fullScreen,
          directDismissed: directDismissed ?? this.directDismissed, haptics: haptics ?? this.haptics,
          language: language ?? this.language, languageChosen: languageChosen ?? this.languageChosen,
          notifSound: notifSound ?? this.notifSound, shareName: shareName ?? this.shareName);
}

/// Smriti Bells: a soft bell at a regular interval. Times are minutes from midnight.
class BellPrefs {
  const BellPrefs({this.enabled = false, this.sound = 'bell1', this.interval = 60, this.rings = 3, this.gap = 1, this.quiet = true,
    this.quietFrom = 1260, this.quietTo = 540, this.onSilent = false});
  final bool enabled, quiet, onSilent;
  final String sound;
  final int interval, rings, gap, quietFrom, quietTo;

  bool inQuiet(int minute) {
    if (!quiet || quietFrom == quietTo) return false;
    final m = minute % 1440;
    return quietFrom > quietTo ? m >= quietFrom || m < quietTo : m >= quietFrom && m < quietTo;
  }

  BellPrefs copyWith({bool? enabled, String? sound, int? interval, int? rings, int? gap, bool? quiet, int? quietFrom, int? quietTo, bool? onSilent}) =>
      BellPrefs(enabled: enabled ?? this.enabled, sound: sound ?? this.sound, interval: interval ?? this.interval, rings: rings ?? this.rings,
          gap: gap ?? this.gap, quiet: quiet ?? this.quiet, quietFrom: quietFrom ?? this.quietFrom, quietTo: quietTo ?? this.quietTo,
          onSilent: onSilent ?? this.onSilent);
}

/// Time spent in a drill. [full] = reached 80% or more, so the drill is done for the day.
class Completion {
  const Completion(this.drillId, this.date, this.seconds, this.atMs, {this.full = true});
  final String drillId;
  final DateTime date;
  final int seconds, atMs;
  final bool full;
}

class ActiveSession {
  const ActiveSession({required this.drillId, required this.startedAt, this.pausedTotal = 0, this.pausedAt = 0, this.office = false});
  final String drillId;
  final int startedAt, pausedTotal, pausedAt;
  final bool office;
  static const pauseLimitMs = 3600000;

  bool get isPaused => pausedAt > 0;
  int elapsedMs(int now) {
    final e = (isPaused ? pausedAt : now) - startedAt - pausedTotal;
    return e < 0 ? 0 : e;
  }

  /// Really running now: not paused, and not left behind (within its own length plus 15 minutes).
  bool isLive(int now, int? minutes) => !isPaused && elapsedMs(now) < ((minutes ?? 60) + 15) * 60000;
  bool pausedTooLong(int now) => isPaused && now - pausedAt >= pauseLimitMs;
  ActiveSession copyWith({int? pausedTotal, int? pausedAt}) => ActiveSession(drillId: drillId, startedAt: startedAt,
      pausedTotal: pausedTotal ?? this.pausedTotal, pausedAt: pausedAt ?? this.pausedAt, office: office);
}

/// Smriti rests for a while. [end] 0 = until the user turns it on. [handled]: its notifications up to this time are dealt with.
class MasterOff {
  const MasterOff({required this.start, this.end = 0, this.reason = '', this.handled = 0});
  final int start, end, handled;
  final String reason;
  bool isOff(int now) => now >= start && (end == 0 || now < end);
  bool isScheduled(int now) => now < start;
  bool hasEnded(int now) => end != 0 && now >= end;
  static const reasons = ['madhuban', 'travel', 'retreat', 'other'];
  @override
  bool operator ==(Object other) =>
      other is MasterOff && other.start == start && other.end == end && other.reason == reason && other.handled == handled;
  @override
  int get hashCode => Object.hash(start, end, reason, handled);
}

String dayKey(DateTime day, String id) => '${iso(day)}|$id';

class AppState {
  const AppState({this.drills = const [], this.prefs = const Prefs(), this.office = const OfficeSchedule(), this.overrides = const [],
    this.completions = const [], this.archivedCount = 0, this.archivedSeconds = 0, this.snoozes = const {}, this.active,
    this.skips = const {}, this.celebrated = '', this.bells = const BellPrefs(), this.discoverSeen = 0, this.goldDay = '',
    this.goldCount = 0, this.journeyStart, this.masterOff});
  final List<Drill> drills;
  final Prefs prefs;
  final OfficeSchedule office;
  final List<DateOverride> overrides;
  final List<Completion> completions;
  final int archivedCount, archivedSeconds, discoverSeen, goldCount;
  final Map<String, int> snoozes;
  final ActiveSession? active;
  final Set<String> skips;
  final String celebrated, goldDay;
  final BellPrefs bells;
  final DateTime? journeyStart;
  final MasterOff? masterOff;

  AppState copyWith({List<Drill>? drills, Prefs? prefs, OfficeSchedule? office, List<DateOverride>? overrides,
    List<Completion>? completions, int? archivedCount, int? archivedSeconds, Map<String, int>? snoozes, ActiveSession? active,
    bool clearActive = false, Set<String>? skips, String? celebrated, BellPrefs? bells, int? discoverSeen, String? goldDay,
    int? goldCount, DateTime? journeyStart, MasterOff? masterOff, bool clearMasterOff = false}) =>
      AppState(drills: drills ?? this.drills, prefs: prefs ?? this.prefs, office: office ?? this.office, overrides: overrides ?? this.overrides,
          completions: completions ?? this.completions, archivedCount: archivedCount ?? this.archivedCount,
          archivedSeconds: archivedSeconds ?? this.archivedSeconds, snoozes: snoozes ?? this.snoozes,
          active: clearActive ? null : active ?? this.active, skips: skips ?? this.skips, celebrated: celebrated ?? this.celebrated,
          bells: bells ?? this.bells, discoverSeen: discoverSeen ?? this.discoverSeen, goldDay: goldDay ?? this.goldDay,
          goldCount: goldCount ?? this.goldCount, journeyStart: journeyStart ?? this.journeyStart,
          masterOff: clearMasterOff ? null : masterOff ?? this.masterOff);

  Drill? drill(String? id) {
    for (final d in drills) {
      if (d.id == id) return d;
    }
    return null;
  }

  Map<String, Object?> toJson() {
    final p = prefs, b = bells, a = active, m = masterOff;
    return {
      'v': 11,
      'drills': [for (final d in drills) d.toJson()],
      'prefs': {'onboarded': p.onboarded, 'mode': p.mode.name, 'defDur': p.defaultDuration, 'reminders': p.remindersOn, 'vib': p.vibration,
        'sound': p.sound, 'notifSound': p.notifSound, 'shareName': p.shareName, 'lang': p.language, 'langChosen': p.languageChosen,
        'appearance': p.appearance.name, 'fsi': p.fullScreen, 'directDismissed': p.directDismissed, 'haptics': p.haptics},
      'office': {'days': office.days, 'start': office.start, 'end': office.end},
      'overrides': [for (final o in overrides) {'date': iso(o.date), 'office': o.office, 'start': o.start, 'end': o.end}],
      'completions': [for (final c in completions) {'id': c.drillId, 'date': iso(c.date), 'sec': c.seconds, 'at': c.atMs, 'full': c.full}],
      'archCount': archivedCount, 'archSec': archivedSeconds, 'snoozes': snoozes, 'skips': skips.toList(), 'celebrated': celebrated,
      'discoverSeen': discoverSeen, 'goldDay': goldDay, 'goldCount': goldCount,
      if (journeyStart != null) 'journeyStart': iso(journeyStart!),
      if (m != null) 'masterOff': {'start': m.start, 'end': m.end, 'reason': m.reason, 'handled': m.handled},
      'bells': {'enabled': b.enabled, 'sound': b.sound, 'interval': b.interval, 'rings': b.rings, 'gap': b.gap, 'quiet': b.quiet,
        'quietFrom': b.quietFrom, 'quietTo': b.quietTo, 'onSilent': b.onSilent},
      if (a != null) 'active': {'id': a.drillId, 'start': a.startedAt, 'pausedTotal': a.pausedTotal, 'pausedAt': a.pausedAt, 'office': a.office},
    };
  }

  factory AppState.fromJson(Map<String, dynamic> r) {
    Map<String, dynamic> obj(String k) => (r[k] as Map?)?.cast<String, dynamic>() ?? const {};
    List<Map<String, dynamic>> list(String k) => [for (final o in (r[k] as List? ?? const [])) (o as Map).cast<String, dynamic>()];
    final p = obj('prefs'), o = obj('office'), b = obj('bells'), a = obj('active'), m = obj('masterOff');
    return AppState(
      drills: [for (final d in list('drills')) Drill.fromJson(d)],
      prefs: Prefs(onboarded: p['onboarded'] ?? false, mode: _enum(PracticeMode.values, p['mode'], PracticeMode.HOME),
          defaultDuration: p['defDur'] ?? 5, remindersOn: p['reminders'] ?? true, vibration: p['vib'] ?? true, sound: p['sound'] ?? true,
          notifSound: p['notifSound'] ?? 'ns1', shareName: p['shareName'] ?? '', language: p['lang'] ?? 'en',
          languageChosen: p['langChosen'] ?? false, appearance: _enum(Appearance.values, p['appearance'], Appearance.SYSTEM),
          fullScreen: p['fsi'] ?? true, directDismissed: p['directDismissed'] ?? false, haptics: p['haptics'] ?? true),
      office: OfficeSchedule(days: o['days'] ?? 0x0D, start: o['start'] ?? 570, end: o['end'] ?? 1110),
      overrides: [for (final x in list('overrides')) DateOverride(parseDay(x['date'])!, x['office'] ?? false, x['start'] ?? 570, x['end'] ?? 1110)],
      completions: [for (final c in list('completions')) Completion(c['id'], parseDay(c['date'])!, c['sec'] ?? 0, c['at'] ?? 0, full: c['full'] ?? true)],
      archivedCount: r['archCount'] ?? 0, archivedSeconds: r['archSec'] ?? 0,
      snoozes: {for (final e in obj('snoozes').entries) e.key: (e.value as num).toInt()},
      skips: {for (final s in (r['skips'] as List? ?? const [])) s as String},
      celebrated: r['celebrated'] ?? '', discoverSeen: r['discoverSeen'] ?? 0, goldDay: r['goldDay'] ?? '', goldCount: r['goldCount'] ?? 0,
      journeyStart: parseDay(r['journeyStart']),
      masterOff: (m['start'] ?? 0) == 0 ? null : MasterOff(start: m['start'], end: m['end'] ?? 0, reason: m['reason'] ?? '', handled: m['handled'] ?? 0),
      bells: BellPrefs(enabled: b['enabled'] ?? false, sound: b['sound'] ?? 'bell1', interval: ((b['interval'] ?? 60) as int).clamp(10, 720),
          rings: ((b['rings'] ?? 3) as int).clamp(1, 10), gap: ((b['gap'] ?? 1) as int).clamp(1, 7), quiet: b['quiet'] ?? true,
          quietFrom: b['quietFrom'] ?? 1260, quietTo: b['quietTo'] ?? 540, onSilent: b['onSilent'] ?? false),
      active: a.isEmpty ? null : ActiveSession(drillId: a['id'], startedAt: a['start'] ?? 0, pausedTotal: a['pausedTotal'] ?? 0,
          pausedAt: a['pausedAt'] ?? 0, office: a['office'] ?? false),
    );
  }
}

/// Tidies the state as the Android app does on every save: closes a drill paused for over an hour or left from another day,
/// takes a past "Once" drill off the schedule, and folds completions older than 21 days into the totals.
AppState compact(AppState s, DateTime now) {
  final today = dayOf(now), ms = now.millisecondsSinceEpoch;
  final a = s.active;
  if (a != null) {
    final started = dayOf(fromMs(a.startedAt));
    final paused = a.pausedTooLong(ms);
    if (paused || started.isBefore(today)) {
      final sec = a.elapsedMs(ms) ~/ 1000;
      final need = s.drill(a.drillId)?.completeAfterSec;
      final full = paused && need != null && sec >= need;
      s = s.copyWith(clearActive: true,
          completions: sec >= 60 ? [...s.completions, Completion(a.drillId, started, sec, ms, full: full)] : s.completions,
          snoozes: full ? ({...s.snoozes}..remove(dayKey(started, a.drillId))) : s.snoozes);
    }
  }
  if (s.drills.any((d) => d.once != null && d.once!.isBefore(today))) {
    s = s.copyWith(drills: [for (final d in s.drills) d.once != null && d.once!.isBefore(today) ? d.copyWith(scheduled: false, clearOnce: true) : d]);
  }
  final cutoff = plusDays(today, -21), pre = '${iso(today)}|';
  final old = [for (final c in s.completions) if (c.date.isBefore(cutoff)) c];
  return s.copyWith(
    completions: old.isEmpty ? s.completions : [for (final c in s.completions) if (!c.date.isBefore(cutoff)) c],
    archivedCount: s.archivedCount + old.where((c) => c.full).length,
    archivedSeconds: s.archivedSeconds + old.fold(0, (n, c) => n + c.seconds),
    snoozes: {for (final e in s.snoozes.entries) if (e.key.startsWith(pre)) e.key: e.value},
    overrides: [for (final o in s.overrides) if (!o.date.isBefore(plusDays(today, -31))) o],
    skips: {for (final k in s.skips) if (k.startsWith(pre)) k},
  );
}
