import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/logic.dart';
import '../data/media.dart';
import '../data/models.dart';
import '../data/time.dart';
import 'kit.dart';
import 'settings.dart';
import 'theme.dart';

enum Step1 { language, welcome, mode, officeDays, drills, bells, notifs, exact, fullscreen, direct, battery, ready }

/// One permission per screen, each with a one-line why. Mode and drills come before any system dialog; every ask has a
/// quiet "Not now". The iPhone needs only the notification permission, so its other permission steps are left out.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, this.at = Step1.language});
  final Step1 at;
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> with WidgetsBindingObserver {
  late Step1 _step = widget.at;
  bool _hearing = false;
  late final Store _store = context.readStore;

  /// Waiting for the user to come back from a system screen.
  bool _waiting = false;
  late final void Function() _off;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _off = Native.on('audioEnded', (k) { if (k == 'bell' && mounted) setState(() => _hearing = false); });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _off();
    Native.call('bellStop');
    super.dispose();
  }

  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state != AppLifecycleState.resumed) return;
    await _store.refreshPerms();
    if (!_waiting || !mounted) return;
    _waiting = false;
    final p = _store.perms;
    // Exact alarms and direct launch stay on their step until they are on; the others move along.
    if ((_step == Step1.exact && !p.exactAlarms) || (_step == Step1.direct && !p.directLaunch)) return;
    _next();
  }

  List<Step1> get _steps {
    final m = _store.s.prefs.mode, a = !_store.ios;
    return [for (final s in Step1.values) if (switch (s) {
      Step1.officeDays => m == PracticeMode.AUTO,
      Step1.exact || Step1.battery => a,
      Step1.fullscreen || Step1.direct => a && m != PracticeMode.OFFICE,
      _ => true,
    }) s];
  }

  void _next() {
    final l = _steps, i = l.indexOf(_step);
    setState(() => _step = l[(i + 1).clamp(0, l.length - 1)]);
  }

  void _back() {
    final l = _steps, i = l.indexOf(_step);
    if (i > 0) setState(() => _step = l[i - 1]);
  }

  void _open(String perm) {
    _waiting = true;
    Native.call('openPerm', perm);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, st = context.store.s, l = _steps, i = l.indexOf(_step), total = l.length - 1;
    return PopScope(canPop: i <= 0, onPopInvokedWithResult: (did, _) { if (!did) _back(); }, child: SafeArea(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Column(children: [
      if (i > 1) SizedBox(height: 56, child: Row(children: [
        IconButton(onPressed: _back, tooltip: tr('Back'), icon: Icon(Icons.keyboard_arrow_left, color: c.ink)), const Spacer(),
        for (var k = 1; k <= total; k++) Container(margin: const EdgeInsets.symmetric(horizontal: 2), height: 4, width: k == i ? 16 : 4,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: k <= i ? c.primary.withValues(alpha: k == i ? 1 : .35) : c.hairline)),
        gapW(8), T('$i of $total', Ty.label, c.inkMuted),
      ])),
      Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: KeyedSubtree(key: ValueKey(_step), child: _body(context, st)))),
    ]))));
  }

  // ---------- pieces ----------

  Widget _frame(String primary, VoidCallback onPrimary, List<Widget> children, {String? second, VoidCallback? onSecond}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.only(top: 16, bottom: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
        SButton(primary, onPrimary, large: true),
        if (second != null) Padding(padding: const EdgeInsets.only(top: 4), child: SButton(second, onSecond ?? _next, kind: Btn.text)) else gapH(8),
        gapH(12),
      ]);

  Widget _title(String title, String body, [IconData? icon]) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (icon != null) ...[IconDisc(icon, c.primaryContainer, c.onPrimaryContainer, size: 52, icons: 24), gapH(20)],
      T(title, Ty.headline, c.ink), gapH(8), T(body, ts(16, 24), c.inkMuted), gapH(24),
    ]);
  }

  Widget _toggle(String title, String sub, bool on, VoidCallback open) {
    final c = context.c;
    return SCard(pad: const EdgeInsets.all(16), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(title, ts(16, 22), c.ink), T(sub, Ty.label, c.inkMuted)])), SSwitch(on, (_) => open())]));
  }

  Widget _body(BuildContext context, AppState st) {
    final c = context.c, p = context.store.perms, store = _store;
    switch (_step) {
      case Step1.language:
        const sub = {'en': 'All text in English', 'hi': 'सारा टेक्स्ट हिन्दी में', 'kn': 'ಎಲ್ಲಾ ಪಠ್ಯ ಕನ್ನಡದಲ್ಲಿ', 'ta': 'எல்லா உரையும் தமிழில்', 'te': 'మొత్తం టెక్స్ట్ తెలుగులో'};
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          gapH(28), const Center(child: SmritiMark(72)), gapH(18), T('Choose your language', ts(26, 36, w6), c.ink, align: TextAlign.center, raw: true),
          T('अपनी भाषा चुनें · ಭಾಷೆ ಆಯ್ಕೆಮಾಡಿ · மொழியைத் தேர்ந்தெடுங்கள் · భాషను ఎంచుకోండి', ts(14, 22, w5), c.ink, align: TextAlign.center, raw: true), gapH(6),
          T('You can change it anytime in Settings', Ty.label, c.inkMuted, align: TextAlign.center, raw: true), gapH(18),
          Expanded(child: SingleChildScrollView(child: Column(spacing: 10, children: [for (final (code, label) in I18n.languages)
            ModeOption(Icons.translate, label, sub[code]!, st.prefs.language == code, () { Native.tick(); store.prefs((x) => x.copyWith(language: code, languageChosen: true)); })]))),
          gapH(12), SButton('Continue', () { if (!st.prefs.languageChosen) store.prefs((x) => x.copyWith(languageChosen: true)); _next(); }, large: true), gapH(20),
        ]);
      case Step1.welcome:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Spacer(flex: 10), const Center(child: SmritiMark(132)), gapH(28), T('SMRITI', ts(46, 54, w6), c.ink, align: TextAlign.center, raw: true), gapH(6),
          T('Pause. Remember. Practise. Continue.', Ty.affirmation.copyWith(fontSize: 18), c.primary, align: TextAlign.center), gapH(20),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 32), child: T('A calm companion for your daily drills of remembrance.', Ty.body, c.inkMuted, align: TextAlign.center)), const Spacer(flex: 12),
          SButton('Begin', _next, large: true), gapH(10), T('Setting up takes about a minute.', Ty.label, c.inkSubtle, align: TextAlign.center), gapH(20),
        ]);
      case Step1.mode:
        Widget o(IconData i, String t, String d, PracticeMode m) => ModeOption(i, t, d, st.prefs.mode == m, () { Native.tick(); store.prefs((x) => x.copyWith(mode: m)); });
        return _frame('Continue', _next, [
          _title('Where do you practise most?', 'This decides how your drills reach you. You can change it anytime.'),
          o(Icons.home_outlined, 'Home', 'Your drill opens full screen with its meditation video and music.', PracticeMode.HOME), gapH(12),
          o(Icons.apartment_outlined, 'Office', store.ios ? 'A notification with a soft chime. The drill opens without sound.' : 'A silent notification and two soft taps. Never any sound.', PracticeMode.OFFICE), gapH(12),
          o(Icons.date_range_outlined, 'Both, on different days', 'Tell SMRITI your office days. It switches to Office mode in office hours and Home mode the rest of the time.', PracticeMode.AUTO),
        ]);
      case Step1.officeDays:
        Widget line(IconData i, Color bg, Color fg, String t) => Row(children: [IconDisc(i, bg, fg, size: 32, icons: 16), gapW(12), Expanded(child: T(t, Ty.label, c.ink))]);
        return _frame('Continue', _next, [
          _title('Your office days', 'Pick the days you go to the office. You can change a single date later.'), T('Office days', Ty.titleMd, c.ink), gapH(10),
          DayCircles(st.office.days, (i) => store.update((s) => s.copyWith(office: s.office.copyWith(days: s.office.days ^ (1 << i)))), size: 42), gapH(8),
          T(daysLong(st.office.days), Ty.label, c.inkMuted), gapH(20), T('Office hours', Ty.titleMd, c.ink), gapH(10), const OfficeHours(), gapH(20),
          SCard(pad: const EdgeInsets.all(16), child: Column(spacing: 10, children: [line(Icons.apartment_outlined, c.surfaceHigh, c.ink, 'Office mode in office hours: a notification with a soft chime'),
            line(Icons.home_outlined, c.primaryContainer, c.onPrimaryContainer, 'Home mode the rest of the time, with the video')])),
        ]);
      case Step1.drills:
        final l = [...st.drills]..sort((a, b) => a.minute.compareTo(b.minute));
        return _frame('Continue', _next, [
          _title('Your drills', 'Eight drills to fill your day with remembrance. You can change these anytime.'),
          Container(padding: const EdgeInsets.all(14), margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(18)), child: Row(children: [
            Icon(Icons.add_circle_outline, size: 22, color: c.onPrimaryContainer), gapW(12),
            Expanded(child: T('You can also create your own drill and choose the time you like.', ts(15, 22, w5), c.onPrimaryContainer))])),
          SCard(pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Column(children: [for (final (i, d) in l.indexed) ...[if (i > 0) const RowLine(),
            Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(d.name, ts(15, 24, w6), c.ink), T('${fmtTime(d.minute)} · ${d.duration} min', Ty.label, c.inkMuted)])),
              SSwitch(d.enabled, (on) => store.setEnabled(d.id, on))]))]])),
        ]);
      case Step1.bells:
        final b = st.bells;
        Widget point(String t, String d) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(margin: const EdgeInsets.only(top: 7), width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c.gold)), gapW(12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(t, ts(15, 24, w6), c.ink), T(d, ts(13, 19, w5), c.inkMuted)]))]));
        void go() { Native.call('bellStop'); _hearing = false; _next(); }
        return _frame(b.enabled ? 'Continue' : 'Turn on Smriti Bells', () { if (!b.enabled) store.bells((x) => x.copyWith(enabled: true)); go(); }, second: b.enabled ? null : 'Not now', onSecond: go, [
          _title('Smriti Bells', 'Between drills, a soft bell rings through the day. Each time you hear it, pause for a breath and remember who you are.', Icons.notifications_none_outlined),
          SCard(pad: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            T('मैं शान्त आत्मा हूँ', ts(22, 30, w6), c.ink, raw: true), T('I am a peaceful soul', ts(14, 22), c.inkMuted), gapH(14),
            point('Rings at your rhythm', 'Every 15 min to 4 hours, lined up with the clock: every hour rings on the hour.'),
            point('As many rings as you like', '1 to 10 rings. Each plays fully, with a 1–7 sec gap you choose.'),
            point('No screen, nothing to tap', 'It sounds like a notification, even when SMRITI is closed, in Home and Office mode.'),
            point('Respects your phone', 'Silent at night (9 PM – 9 AM), on silent or Do Not Disturb, and whenever a drill rings.'), gapH(6),
            SButton(_hearing ? 'Stop' : 'Hear the Default bell', () { setState(() => _hearing = !_hearing); _hearing ? Native.call('bellPlay', {'sound': b.sound, 'rings': 1, 'gap': 1}) : Native.call('bellStop'); }, kind: Btn.tonal),
          ])), gapH(12),
          T('Starts with 3 rings every hour. Change the sound, interval, rings and gap anytime in the Smriti Bells tab.', Ty.label, c.inkMuted),
        ]);
      case Step1.notifs:
        final b = ts(14, 20, w6);
        return _frame('Allow notifications', () async {
          await Native.call('askNotifications');
          await store.refreshPerms();
          if (mounted) _next();
        }, second: 'Not now', [
          _title('So your drills can reach you', 'SMRITI sends one gentle reminder at each drill time, and a soft bell if you turn on Smriti Bells.', Icons.notifications_outlined),
          const Eyebrow('What it looks like'), gapH(10),
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: c.dark ? c.surfaceHigh : const Color(0xFFE8E1D3), borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.primary), child: Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white))),
              gapW(8), Expanded(child: T('SMRITI · now', Ty.label, c.inkMuted)), Icon(Icons.vibration, size: 16, color: c.inkMuted)]), gapH(8),
            T('Soul Consciousness · 3 min', ts(15, 24, w6), c.ink), T('A moment for remembrance', Ty.body, c.inkMuted), gapH(10),
            Row(children: [T('Begin', b, c.primary), gapW(24), T('In 10 min', b, c.primary)]),
          ])),
        ]);
      case Step1.exact:
        final ok = p.exactAlarms;
        return _frame(ok ? 'Continue' : 'Open settings', ok ? _next : () => _open('exactAlarms'), second: ok ? null : 'Not now', [
          _title('Exact timing', 'So 12:00 means 12:00, not a few minutes later. Android keeps this in a separate setting.', Icons.schedule), const Eyebrow('In settings, turn this on'), gapH(10),
          _toggle('Allow setting alarms and reminders', 'SMRITI', ok, () => _open('exactAlarms')), gapH(12),
          T(ok ? 'All set — exact timing is on.' : 'When you come back, SMRITI checks it for you.', Ty.label, ok ? c.sage : c.inkSubtle),
        ]);
      case Step1.fullscreen:
        return _frame('Allow full-screen reminders', () { store.prefs((x) => x.copyWith(fullScreen: true)); p.fullScreen ? _next() : _open('fullScreen'); },
            second: 'Use notifications instead', onSecond: () { store.prefs((x) => x.copyWith(fullScreen: false)); _next(); }, [
          Align(alignment: Alignment.centerLeft, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(20)), child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.home_outlined, size: 14, color: c.onPrimaryContainer), gapW(4), T('Home mode', Ty.label, c.onPrimaryContainer)]))), gapH(10),
          _title('Full-screen reminders', 'At drill time, your drill gently fills the screen, even on the lock screen.'),
          Center(child: Container(width: 180, height: 300, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), image: DecorationImage(image: AssetImage(sceneOf('supremesoul').poster), fit: BoxFit.cover)),
              child: Container(color: Palette.veil, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                T('TIME FOR YOUR DRILL', ts(7, 10, w6, .8), Palette.veilMuted), T('Farishta Swarup', ts(20, 24, w6), Palette.veilInk), const Spacer(),
                Container(height: 26, alignment: Alignment.center, decoration: BoxDecoration(color: Palette.veilInk, borderRadius: BorderRadius.circular(13)), child: T('Begin drill', ts(10, 14, w5), const Color(0xFF1F2624))), gapH(6),
                T('Remind in 10 min  ·  Cancel drill', ts(9, 13, w5), Palette.veilInk, align: TextAlign.center, max: 1)])))), gapH(14),
          T('If you skip this, drills arrive as notifications instead.', Ty.label, c.inkSubtle, align: TextAlign.center),
        ]);
      case Step1.direct:
        final ok = p.directLaunch;
        return _frame(ok ? 'Continue' : 'Open settings', ok ? _next : () => _open('directLaunch'), second: ok ? null : 'Not now', [
          _title('Open drills directly', "So at drill time your drill opens full screen straight away, even while you're using the phone, instead of a notification you have to tap.", Icons.fullscreen), const Eyebrow('In settings, turn this on'), gapH(10),
          _toggle('Display over other apps', 'SMRITI · called "Appear on top" on Samsung', ok, () => _open('directLaunch')), gapH(12),
          T(ok ? 'All set — Home drills will open by themselves.' : 'SMRITI only uses this to open your drill at its time. In Office mode drills come as a notification.', Ty.label, ok ? c.sage : c.inkSubtle),
        ]);
      case Step1.battery:
        return _frame(p.battery ? 'Continue' : 'Open battery settings', p.battery ? _next : () => _open('battery'), second: 'Not now', [
          _title('Keep reminders alive', "Some phones pause apps to save battery. Set SMRITI's battery use to Unrestricted so every drill and bell arrives on time.", Icons.battery_full),
          PhoneTips(maker: store.maker, tips: store.tips),
        ]);
      case Step1.ready:
        final next = nextDrill(st, Clock.now()), ok = !p.anyBlocked, m = st.prefs.mode;
        Widget row(String l, String v, [IconData? i, Color? col]) => Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(children: [Expanded(child: T(l, Ty.body, c.inkMuted)),
          if (i != null) ...[Icon(i, size: 16, color: col ?? c.ink), gapW(4)], T(v, ts(15, 22, w6), col ?? c.ink)]));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          gapH(24), Center(child: Container(width: 150, height: 150, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c.gold.withValues(alpha: .35), c.gold.withValues(alpha: 0)])), child: const SmritiMark(76))), gapH(28),
          T("You're ready", Ty.headline, c.ink, align: TextAlign.center), gapH(6),
          T(next != null ? 'Your first drill is at ${fmtClock(next.when)}.' : "Turn on a drill whenever you're ready.", Ty.body, c.inkMuted, align: TextAlign.center), gapH(24),
          SCard(pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Column(children: [
            row('Practice mode', switch (m) { PracticeMode.HOME => 'Home', PracticeMode.OFFICE => 'Office', _ => 'Both' }, switch (m) { PracticeMode.HOME => Icons.home_outlined, PracticeMode.OFFICE => Icons.apartment_outlined, _ => Icons.date_range_outlined }), const RowLine(),
            row('Drills on', '${st.drills.where((d) => d.enabled).length} of ${st.drills.length}'), const RowLine(),
            row('Reminders', ok ? 'Working' : 'Needs attention', ok ? Icons.check_circle_outline : Icons.error_outline, ok ? c.sage : c.goldInk)])),
          if (!ok) ...[gapH(10), T('You can fix this anytime in Settings › Permission health.', Ty.label, c.inkSubtle, align: TextAlign.center)],
          const Spacer(), SButton('Go to Today', store.finishOnboarding, large: true), gapH(20),
        ]);
    }
  }
}

/// "On this phone · Samsung": the maker's own steps that keep reminders on time.
class PhoneTips extends StatelessWidget {
  const PhoneTips({super.key, required this.maker, required this.tips});
  final String maker;
  final List<String> tips;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SCard(pad: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Eyebrow('On this phone · $maker'), gapH(10),
      for (final (i, t) in tips.indexed) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
        Container(width: 22, height: 22, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.surfaceSunk), child: T('${i + 1}', ts(11, 14, w5), c.ink, raw: true)), gapW(10), Expanded(child: T(t, Ty.label, c.ink))])),
    ]));
  }
}
