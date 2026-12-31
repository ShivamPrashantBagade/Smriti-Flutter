import 'package:flutter/material.dart';

import '../app.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/logic.dart';
import '../data/master_off.dart';
import '../data/media.dart';
import '../data/models.dart';
import '../data/time.dart';
import 'drills.dart';
import 'kit.dart';
import 'master_off.dart';
import 'theme.dart';
import 'today.dart';

const privacyUrl = 'https://shivamprashantbagade.github.io/smriti-privacy/';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _taps = 0;
  @override
  void initState() {
    super.initState();
    context.readStore.refreshPerms();
  }

  Widget _card(List<Widget> rows) => SCard(pad: EdgeInsets.zero, child: Column(children: [for (final (i, r) in rows.indexed) ...[if (i > 0) const RowLine(), r]]));

  void _choose(String title, List<(String, bool, VoidCallback)> options, {String? note, bool raw = false}) => dialog(context, title: title, actions: (x) => [textButton(x, 'Close', () => Navigator.pop(x))], body: (x) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (l, on, f) in options) RadioLine(l, on, () { Navigator.pop(x); f(); }, raw: raw), if (note != null) ...[gapH(6), T(note, Ty.label, x.c.inkSubtle)]]));

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.store, st = store.s, p = st.prefs, perms = store.perms, now = Clock.ms(), m = st.masterOff;
    final state = m == null ? lt('Smriti is on · pause everything') : m.isScheduled(now) ? lt('Scheduled from {1}', whenText(m.start)) : m.end != 0 ? lt('Off until {1}', whenText(m.end)) : lt('Off until you turn it back on');
    void open(String k) => Native.call('openPerm', k);
    return Page1(bar: const TopBar('Settings'), children: [
      gapH(12), _card([SettingRow(lt('Master Off'), desc: state, value: m?.isOff(now) == true ? 'Off' : null, onTap: () => showMasterOffSheet(context))]),
      const SectionLabel('Practice'),
      _card([
        SettingRow('Practice mode', value: switch (p.mode) { PracticeMode.HOME => 'Home', PracticeMode.OFFICE => 'Office', _ => 'Office days' },
            valueIcon: switch (p.mode) { PracticeMode.HOME => Icons.home_outlined, PracticeMode.OFFICE => Icons.apartment_outlined, _ => Icons.date_range_outlined }, onTap: () => showModeSheet(context)),
        SettingRow('Office days', desc: 'Switches modes automatically', value: daysSummary(st.office.days), onTap: () => openPage(context, const OfficeDaysScreen())),
        SettingRow('Default duration', value: '${p.defaultDuration} min', onTap: () => dialog(context, title: 'Default duration', actions: (x) => [textButton(x, 'Close', () => Navigator.pop(x))], body: (x) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final d in ({...durationPresets, p.defaultDuration}.toList()..sort())) SelectChip('$d min', p.defaultDuration == d, () { store.prefs((q) => q.copyWith(defaultDuration: d)); Navigator.pop(x); })]))),
        SettingRow('Language', value: I18n.nameOf(p.language), rawValue: true, onTap: () => _choose('Language', raw: true, [for (final (code, l) in I18n.languages) (l, p.language == code, () => store.prefs((q) => q.copyWith(language: code, languageChosen: true)))])),
        SettingRow('Appearance', value: p.appearance.label, onTap: () => _choose('Appearance', note: 'The 9:30 PM Night Reflection always opens in Night.', [for (final a in Appearance.values) (a.label, p.appearance == a, () => store.prefs((q) => q.copyWith(appearance: a)))])),
      ]),
      const SectionLabel('Reminders'),
      _card([
        SwitchRow('Reminders', null, p.remindersOn, (on) => store.prefs((q) => q.copyWith(remindersOn: on))),
        SwitchRow('Vibration', 'Two soft taps when a drill begins', p.vibration, (on) => store.prefs((q) => q.copyWith(vibration: on))),
        SwitchRow('Reminder sound', 'A sound with every drill reminder, at notification volume. Off: the reminder only vibrates.', p.sound, (on) => store.prefs((q) => q.copyWith(sound: on))),
        if (p.sound) SettingRow('Notification sound', desc: notifLabel(p.notifSound), onTap: () => showDialog(context: context, builder: (_) => const _NotifSound())),
        SwitchRow('Haptic feedback', 'Gentle vibrations on taps, Begin and completion', p.haptics, (on) => store.prefs((q) => q.copyWith(haptics: on))),
      ]),
      if (!store.ios) ...[
        const SectionLabel('Smriti Bells'),
        _card([SwitchRow('Ring when silent', 'Plays the bell at media volume, so it still rings when the phone is on silent or notifications are muted, for example at the office. Quiet hours still apply.', st.bells.onSilent, (on) => store.bells((b) => b.copyWith(onSilent: on)))]),
      ],
      const SectionLabel('Permission health'),
      Padding(padding: const EdgeInsets.only(left: 4, bottom: 10), child: T('What keeps your reminders arriving on time.', Ty.label, c.inkMuted)),
      Column(spacing: 8, children: [
        _Perm('Notifications', perms.notifications ? 0 : 2, () => open('notifications')),
        if (!store.ios) ...[
          _Perm('Exact alarms', perms.exactAlarms ? 0 : 2, () => open('exactAlarms')),
          _Perm('Full-screen reminders', perms.fullScreen && p.fullScreen ? 0 : 1, note: 'Needs attention · arriving as notifications', () { if (!p.fullScreen) store.prefs((q) => q.copyWith(fullScreen: true)); if (!perms.fullScreen) open('fullScreen'); }),
          _Perm('Open drills directly', perms.directLaunch ? 0 : 1, note: 'Needs attention · Home drills arrive as a notification first', () => open('directLaunch')),
          _Perm('Battery optimisation', perms.battery ? 0 : 1, note: 'Needs attention · phone may pause reminders', () => open('battery')),
        ],
      ]),
      const SectionLabel('Drills'),
      _card([SettingRow('Restore starter drills', desc: 'Replace your drills with the eight starter drills. Your journey is kept.', onTap: () => dialog(context, title: 'Restore starter drills?', body: (x) => T('Your current drills are replaced by the eight starter drills. Your journey and settings stay as they are.', Ty.body, x.c.inkMuted),
          actions: (x) => [textButton(x, 'Cancel', () => Navigator.pop(x)), textButton(x, 'Restore', () { store.restoreStarters(); Navigator.pop(x); })]))]),
      const SectionLabel('Help'),
      _card([
        SettingRow('Send feedback', desc: 'Opens your email app with a message to the SMRITI team', onTap: () => Native.call('feedback')),
        SettingRow('Reminder check', desc: 'Test a drill notification and see what happened at past drill times', onTap: () => showDialog(context: context, builder: (_) => const _ReminderCheck())),
        SettingRow('Privacy policy', desc: 'No data is collected. Opens the policy in your browser', onTap: () async { final ok = await Native.call<bool>('openUrl', privacyUrl); if (ok != true && context.mounted) toast(context, '${tr('No browser found. Visit')} $privacyUrl'); }),
      ]),
      const SectionLabel('About'),
      SCard(pad: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const SmritiMark(36), gapW(12), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('SMRITI', Ty.titleMd, c.ink, raw: true),
          // Tapping the version 7 times makes a test crash, to check the crash report end to end.
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: () { _taps++; if (_taps >= 4 && _taps < 7) toast(context, tr('${7 - _taps} more taps for a test crash')); if (_taps == 7) Native.call('testCrash'); }, child: T('Version ${store.version} · works fully offline', Ty.label, c.inkMuted))])]), gapH(10),
        T('Pause. Remember. Practise. Continue.', ts(15, 24).copyWith(fontStyle: FontStyle.italic), c.primary), T('Everything stays on this phone. No account, no tracking.', Ty.label, c.inkSubtle)])),
      gapH(32),
    ]);
  }
}

class _Perm extends StatelessWidget {
  const _Perm(this.name, this.level, this.onFix, {this.note = 'Needs attention'});
  final String name, note;

  /// 0 working, 1 needs attention, 2 blocked.
  final int level;
  final VoidCallback onFix;
  @override
  Widget build(BuildContext context) {
    final c = context.c, fg = [c.sage, c.goldInk, c.onErrorContainer][level];
    return SCard(radius: 16, color: [c.surface, c.goldContainer, c.errorContainer][level], pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(name, ts(15, 22, w6), level == 2 ? c.onErrorContainer : c.ink), Row(children: [Icon([Icons.check_circle_outline, Icons.error_outline, Icons.cancel_outlined][level], size: 14, color: fg), gapW(4), Expanded(child: T(['Working', note, 'Off — reminders may not arrive'][level], Ty.label, fg))])])),
      if (level > 0) SButton('Fix', onFix, kind: level == 1 ? Btn.tonal : Btn.filled, compact: true)]));
  }
}

/// The phone's reminder settings, a button that shows a real drill notification now, and the log of recent drill times.
class _ReminderCheck extends StatefulWidget {
  const _ReminderCheck();
  @override
  State<_ReminderCheck> createState() => _ReminderCheckState();
}

class _ReminderCheckState extends State<_ReminderCheck> {
  String _health = '', _log = '', _result = '';
  @override
  void initState() {
    super.initState();
    _load();
  }
  Future<void> _load() async {
    final h = await Native.call<String>('health') ?? '', l = await Native.call<String>('reminderLog') ?? '';
    if (mounted) setState(() { _health = h; _log = l; });
  }
  Future<void> _test() async {
    final d = context.readStore.s.drills.firstOrNull;
    if (d == null) return setState(() => _result = 'Add a drill first.');
    final r = await Native.call<Map>('testReminder', {'title': tr('${d.name} · ${d.duration} min'), 'body': tr(d.line), 'id': d.id}) ?? const {};
    setState(() => _result = r['ok'] == true ? 'Test sent: a notification for ${d.name} should appear now, with the chime if Sound is on.' : 'Your phone did not show it: ${r['why']}');
    _load();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c, lines = _log.trim().split('\n'), recent = lines.sublist(lines.length > 60 ? lines.length - 60 : 0).join('\n');
    return AlertDialog(title: T('Reminder check', Ty.titleLg, c.ink), content: SizedBox(width: 400, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      T(_health, Ty.label, c.ink), if (_result.isNotEmpty) ...[gapH(8), T(_result, Ty.labelBold, c.primary)], gapH(10), T('Recent drill times', Ty.labelBold, c.ink), T(recent.isEmpty ? 'Nothing yet. Entries appear when a drill time comes.' : recent, ts(11, 15, w5), c.inkMuted)]))),
      actions: [textButton(context, 'Close', () => Navigator.pop(context)), textButton(context, 'Test now', _test), textButton(context, 'Email it', () => Native.call('emailReminders', '$_health\n$_log'))]);
  }
}

/// Pick the sound of drill reminders, with a play button to hear each at notification volume.
class _NotifSound extends StatefulWidget {
  const _NotifSound();
  @override
  State<_NotifSound> createState() => _NotifSoundState();
}

class _NotifSoundState extends State<_NotifSound> {
  late String _sel = context.readStore.s.prefs.notifSound;
  String? _on;
  late final void Function() _off = Native.on('audioEnded', (k) { if (k == 'notif' && mounted) setState(() => _on = null); });
  @override
  void initState() {
    super.initState();
    _off;
  }
  @override
  void dispose() {
    _off();
    Native.call('notifStop');
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(title: T('Notification sound', Ty.titleLg, c.ink), content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T("Plays with every drill reminder, at the phone's notification volume.", Ty.label, c.inkMuted), gapH(8),
      for (final (k, l, d) in notifSounds) InkWell(borderRadius: BorderRadius.circular(14), onTap: () => setState(() => _sel = k), child: Row(children: [Padding(padding: const EdgeInsets.fromLTRB(4, 12, 12, 12), child: RadioDot(_sel == k)), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(l, Ty.body, c.ink), T(d, Ty.label, c.inkMuted)])),
        IconButton(tooltip: tr(_on == k ? 'Stop' : 'Play'), onPressed: () { if (_on == k) { Native.call('notifStop'); setState(() => _on = null); } else { Native.call('notifPlay', k); setState(() => _on = k); } }, icon: Icon(_on == k ? Icons.stop_rounded : Icons.play_arrow_rounded, color: c.primary))]))]),
      actions: [textButton(context, 'Cancel', () => Navigator.pop(context)), textButton(context, 'Save', () { context.readStore.prefs((p) => p.copyWith(notifSound: _sel)); Navigator.pop(context); })]);
  }
}

// ---------- office days ----------

class OfficeHours extends StatelessWidget {
  const OfficeHours({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.store, o = store.s.office;
    Future<void> pick(bool start) async {
      final m = await pickTime(context, start ? o.start : o.end);
      if (m != null) store.update((s) => s.copyWith(office: start ? s.office.copyWith(start: m) : s.office.copyWith(end: m)));
    }
    return Row(spacing: 12, children: [Expanded(child: PickerField(fmtTime(o.start), () => pick(true), label: 'Starts')), Expanded(child: PickerField(fmtTime(o.end), () => pick(false), label: 'Ends'))]);
  }
}

class OfficeDaysScreen extends StatefulWidget {
  const OfficeDaysScreen({super.key});
  @override
  State<OfficeDaysScreen> createState() => _OfficeDaysScreenState();
}

class _OfficeDaysScreenState extends State<OfficeDaysScreen> {
  bool _hours = false;
  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.store, st = store.s, today = Clock.today(), mon = plusDays(today, 1 - today.weekday), sun = plusDays(mon, 6);
    return Page1(bar: const TopBar('Office days'), children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: T('SMRITI moves to Office mode during your office hours and back to Home mode after.', Ty.body, c.inkMuted)), gapH(14),
      SCard(pad: EdgeInsets.zero, child: SwitchRow('Switch modes automatically', 'You can still switch by hand from Today', st.prefs.mode == PracticeMode.AUTO, (on) => store.prefs((p) => p.copyWith(mode: on ? PracticeMode.AUTO : PracticeMode.HOME)))),
      const SectionLabel('Every week'),
      SCard(pad: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [DayCircles(st.office.days, (i) => store.update((s) => s.copyWith(office: s.office.copyWith(days: s.office.days ^ (1 << i)))), size: 36), gapH(8), T('Office on ${daysLong(st.office.days)}', Ty.label, c.inkMuted)])), const RowLine(),
        SettingRow('Office hours', value: fmtHours(st.office.start, st.office.end), onTap: () => setState(() => _hours = !_hours)), if (_hours) const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 14), child: OfficeHours()), const RowLine(),
        const SettingRow('Outside office hours', value: 'Home', valueIcon: Icons.home_outlined, chevron: false)])),
      SectionLabel('This week', trailing: '${mon.month == sun.month ? mon.day : dMon(mon)}–${dMonth(sun)}'),
      SCard(pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 2), child: Column(children: [for (var i = 0; i < 7; i++) ...[if (i > 0) const RowLine(), _week(context, st, plusDays(mon, i), today)]])), gapH(14),
      Align(alignment: Alignment.centerLeft, child: SButton('Change a date', () => openPage(context, const ChangeDateScreen()), kind: Btn.tonal, compact: true, icon: Icons.date_range_outlined)), gapH(32),
    ]);
  }

  Widget _week(BuildContext context, AppState st, DateTime d, DateTime today) {
    final c = context.c, w = officeWindow(st, d), ov = overrideFor(st, d), now = d == today, hours = w == null ? '' : fmtHours(w.$1, w.$2);
    final sub = ov != null ? (w != null ? 'Changed for this date · $hours' : 'Changed for this date') : w != null ? '$hours${now ? ', then Home' : ''}' : null;
    return InkWell(onTap: () => _daySheet(context, d), child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
      Container(width: 40, padding: const EdgeInsets.symmetric(vertical: 4), decoration: BoxDecoration(color: now ? c.primary : null, borderRadius: BorderRadius.circular(8)), child: Column(children: [T(shortDays[d.weekday - 1], ts(11, 15, w5), now ? c.onPrimary : c.inkMuted), T('${d.day}', ts(15, 22, w6), now ? c.onPrimary : c.ink, raw: true)])), gapW(12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('${w != null ? 'Office' : 'Home all day'}${now ? ' · today' : ''}', ts(15, 22, w6), c.ink), if (sub != null) T(sub, Ty.label, c.inkMuted)])),
      w != null ? IconDisc(Icons.apartment_outlined, c.surfaceHigh, c.ink, size: 30, icons: 16) : IconDisc(Icons.home_outlined, c.primaryContainer, c.onPrimaryContainer, size: 30, icons: 16)])));
  }
}

void _daySheet(BuildContext context, DateTime d) => sheet(context, (_) => _DaySheet(d));

class _DaySheet extends StatefulWidget {
  const _DaySheet(this.d);
  final DateTime d;
  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  late final Store _store = context.readStore;
  late final bool _weekly = weeklyIsOffice(_store.s, widget.d);
  late final DateOverride? _ov = overrideFor(_store.s, widget.d);
  late bool _office = _ov?.office ?? _weekly;
  late int _start = _ov?.start ?? _store.s.office.start, _end = _ov?.end ?? _store.s.office.end;
  bool _every = false;

  void _save() {
    final d = widget.d;
    _store.update((s) {
      final others = [for (final o in s.overrides) if (o.date != d) o];
      if (_every) {
        final days = _office ? s.office.days | dayBit(d.weekday) : s.office.days & ~dayBit(d.weekday);
        return s.copyWith(office: _office ? OfficeSchedule(days: days, start: _start, end: _end) : s.office.copyWith(days: days), overrides: others);
      }
      final same = _office == _weekly && (!_office || (_start == s.office.start && _end == s.office.end));
      return s.copyWith(overrides: same ? others : [...others, DateOverride(d, _office, _start, _end)]);
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, d = widget.d;
    Widget tile(IconData i, String l, bool on, VoidCallback f) => Expanded(child: Tap(radius: 16, color: on ? c.primaryContainer : null, border: Border.all(width: on ? 1.5 : 1, color: on ? c.primary : c.outline), onTap: f, child: SizedBox(height: 52, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(i, size: 18, color: on ? c.onPrimaryContainer : c.ink), gapW(8), T(l, Ty.labelLg, on ? c.onPrimaryContainer : c.ink)]))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T(weekdayDMonth(d), Ty.titleLg, c.ink), T(_weekly ? 'Usually an Office day' : 'Usually a Home day', Ty.body, c.inkMuted), gapH(16),
      Row(spacing: 12, children: [tile(Icons.home_outlined, 'Home', !_office, () => setState(() => _office = false)), tile(Icons.apartment_outlined, 'Office', _office, () => setState(() => _office = true))]),
      if (_office) ...[gapH(12), Row(spacing: 12, children: [
        Expanded(child: PickerField(fmtTime(_start), () async { final m = await pickTime(context, _start); if (m != null) setState(() => _start = m); }, label: 'Starts')),
        Expanded(child: PickerField(fmtTime(_end), () async { final m = await pickTime(context, _end); if (m != null) setState(() => _end = m); }, label: 'Ends'))])],
      gapH(16), T('Apply to', Ty.titleMd, c.ink), RadioLine('Only ${dMonth(d)}', !_every, () => setState(() => _every = false)), RadioLine('Every ${longDays[d.weekday - 1]}', _every, () => setState(() => _every = true)), gapH(16),
      SButton('Save', _save, large: true),
    ]);
  }
}

class ChangeDateScreen extends StatefulWidget {
  const ChangeDateScreen({super.key});
  @override
  State<ChangeDateScreen> createState() => _ChangeDateScreenState();
}

class _ChangeDateScreenState extends State<ChangeDateScreen> {
  late DateTime _m = DateTime.utc(Clock.today().year, Clock.today().month);
  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.store, st = store.s, today = Clock.today();
    final changed = [for (final o in st.overrides) if (!o.date.isBefore(today)) o]..sort((a, b) => a.date.compareTo(b.date));
    Widget key(Widget dot, String t) => Row(children: [dot, gapW(5), T(t, Ty.label, c.inkMuted), gapW(14)]);
    Widget dot(double s, {Color? fill, Color? line}) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: line == null ? null : Border.all(color: line)));
    return Page1(bar: const TopBar('Change a date'), footer: SizedBox(width: double.infinity, child: SButton('Done', () => Navigator.pop(context), large: true)), children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: T('A holiday, leave or an extra day in the office. Your weekly pattern stays as it is.', Ty.body, c.inkMuted)), gapH(14),
      SCard(pad: const EdgeInsets.all(14), child: Column(children: [
        MonthHead(_m, onPrev: () => setState(() => _m = DateTime.utc(_m.year, _m.month - 1)), onNext: () => setState(() => _m = DateTime.utc(_m.year, _m.month + 1)), style: Ty.titleMd),
        MonthGrid(_m, (d) {
          final now = d == today, w = officeWindow(st, d) != null;
          return AspectRatio(aspectRatio: 1, child: Padding(padding: const EdgeInsets.all(3), child: Tap(radius: 40, color: w ? c.surfaceHigh : null, border: now ? Border.all(width: 1.5, color: c.primary) : null, onTap: () => _daySheet(context, d), child: Stack(alignment: Alignment.center, children: [
            T('${d.day}', now ? Ty.labelBold : Ty.label, c.ink, raw: true), if (overrideFor(st, d) != null) Positioned(bottom: 4, child: dot(5, fill: c.saffron))]))));
        }), gapH(8),
        Row(children: [key(dot(10, fill: c.surfaceHigh), 'Office'), key(dot(10, line: c.outline), 'Home'), key(dot(6, fill: c.saffron), 'Changed')])])),
      if (changed.isNotEmpty) ...[const SectionLabel('Changed dates'), SCard(pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 2), child: Column(children: [for (final (i, o) in changed.indexed) ...[if (i > 0) const RowLine(), Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('${shortDays[o.date.weekday - 1]}, ${dMonth(o.date)}', ts(15, 22, w6), c.ink), T(o.office ? 'Office, ${fmtHours(o.start, o.end)}' : 'Home all day', Ty.label, c.inkMuted)])),
        SButton('Undo', () => store.update((s) => s.copyWith(overrides: [for (final x in s.overrides) if (x.date != o.date) x])), kind: Btn.text, compact: true)]))]]))],
      gapH(16),
    ]);
  }
}

class MonthHead extends StatelessWidget {
  const MonthHead(this.m, {super.key, this.onPrev, this.onNext, required this.style});
  final DateTime m;
  final VoidCallback? onPrev, onNext;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(children: [IconButton(onPressed: onPrev, tooltip: tr('Previous month'), icon: Icon(Icons.keyboard_arrow_left, color: onPrev == null ? c.inkSubtle : c.ink)), Expanded(child: T(monthYear(m), style, c.ink, align: TextAlign.center)),
      IconButton(onPressed: onNext, tooltip: tr('Next month'), icon: Icon(Icons.keyboard_arrow_right, color: onNext == null ? c.inkSubtle : c.ink))]);
  }
}

/// M T W T F S S and the days of month [m].
class MonthGrid extends StatelessWidget {
  const MonthGrid(this.m, this.cell, {super.key});
  final DateTime m;
  final Widget Function(DateTime) cell;
  @override
  Widget build(BuildContext context) {
    final lead = m.weekday - 1, n = DateTime.utc(m.year, m.month + 1, 0).day;
    return Column(children: [
      Row(children: [for (final l in letterDays) Expanded(child: T(l, ts(11, 16, w6), context.c.inkMuted, align: TextAlign.center, raw: true))]), gapH(6),
      for (var r = 0; r < (lead + n + 6) ~/ 7; r++) Row(children: [for (var k = 0; k < 7; k++) Expanded(child: Center(child: r * 7 + k < lead || r * 7 + k >= lead + n ? const SizedBox() : cell(plusDays(m, r * 7 + k - lead))))]),
    ]);
  }
}
