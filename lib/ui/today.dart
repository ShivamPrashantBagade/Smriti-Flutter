import 'dart:math' as math;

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
import 'effects.dart';
import 'golden.dart';
import 'kit.dart';
import 'master_off.dart';
import 'settings.dart';
import 'share.dart';
import 'theme.dart';

/// A new header picture each day, in order, then the list starts again.
String headerFor(DateTime day) => 'assets/headers/${headers[epochDay(day) % headers.length]}.webp';

const _side = EdgeInsets.symmetric(horizontal: 20);

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});
  @override
  Widget build(BuildContext context) => NowBuilder(builder: (_, now) => _Today(now));
}

class _Today extends StatefulWidget {
  const _Today(this.now);
  final DateTime now;
  @override
  State<_Today> createState() => _TodayState();
}

class _TodayState extends State<_Today> {
  final _scroll = ScrollController();
  bool _over = true, _celebrating = false;
  int _burst = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final o = _scroll.offset < 220;
      if (o != _over) setState(() => _over = o);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Once a day, when Today is on screen after the last drill is done: confetti, a light haptic and a gentle sound.
  Future<void> _celebrate(Store store, String day) async {
    if (_celebrating) return;
    _celebrating = true;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (mounted && store.s.celebrated != day && WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) {
      Native.call('celebrate');
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (mounted && !store.reducedMotion) setState(() => _burst++);
      if (store.s.prefs.haptics) Native.call('haptic', 'celebrate');
      store.update((s) => s.copyWith(celebrated: day));
    }
    _celebrating = false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.store, st = store.s, now = Clock.now(), ms = now.millisecondsSinceEpoch;   // not [widget.now]: a change such as Master Off starting may come in between
    final m = st.masterOff, off = m?.isOff(ms) ?? false, scheduled = m?.isScheduled(ms) ?? false;
    final items = todayItems(st, now), next = nextDrill(st, now), today = dayOf(now), key = iso(today);
    final done = [for (final i in items) if (i.status == RowStatus.done) i];
    final pending = [for (final i in items) if (i.status != RowStatus.done && !(!off && next?.today == true && i.drill.id == next!.drill.id)) i];
    final sec = st.completions.where((x) => x.date == today).fold(0, (n, x) => n + x.seconds);
    final all = items.isNotEmpty && done.length == items.length;
    final showNext = next != null && (next.today || items.isEmpty) && !off;
    if (all && (st.celebrated != key || st.goldDay != key)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (store.s.goldDay != key) store.update((s) => s.copyWith(goldDay: key, goldCount: s.goldCount + 1));
        if (store.s.celebrated != key) _celebrate(store, key);
      });
    }
    final gold = st.goldDay == key ? st.goldCount - 1 : st.goldCount;
    Widget pad(Widget w, {bool grey = true}) => Padding(padding: _side, child: Greyed(off && grey, child: w));
    final perms = store.perms;
    return Bars(lightIcons: _over || c.dark, child: Stack(children: [
      ColoredBox(color: c.canvas, child: SingleChildScrollView(controller: _scroll, child: Padding(padding: const EdgeInsets.only(bottom: 24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
        Stack(children: [
          _Header(now, off),
          Padding(padding: const EdgeInsets.fromLTRB(20, 236, 20, 0), child:
              off ? MasterOffCard(m!, () => showMasterOffSheet(context))
              : all && !showNext ? GoldenCard(gold, done.length, math.max(1, (sec + 30) ~/ 60), onShare: () => showShareSheet(context))
              : _Progress(done.length, items.length, sec, pending.length + (next?.today == true ? 1 : 0))),
        ]),
        if (scheduled) pad(MasterOffCard(m!, () => showMasterOffSheet(context)), grey: false),
        if (store.crashWaiting) pad(_Crash(store)),
        if (perms.anyBlocked) pad(_Blocked(perms))
        else if (!perms.directLaunch && !store.ios && st.prefs.mode != PracticeMode.OFFICE && !st.prefs.directDismissed) pad(_Direct(store)),
        if (items.isEmpty && next == null) pad(_Empty(() => Home.go(context, 1)))
        else ...[
          if (showNext) pad(_Next(next.drill, nextEyebrow(next, now))),
          if (pending.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.fromLTRB(22, 10, 22, 0), child: Greyed(off, child: Row(children: [
              Expanded(child: T("Today's drills", Ty.titleMd, c.ink)), T('${pending.length} ${pending.length == 1 ? 'drill' : 'drills'}', Ty.label, c.inkMuted)]))),
            pad(SCard(pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Column(children: [
              for (final (i, r) in pending.indexed) ...[if (i > 0) const RowLine(), _Pending(r, off)]]))),
          ],
          if (done.isNotEmpty) pad(_Completed(done, st, today)),
        ],
      ])))),
      Positioned.fill(child: ConfettiBurst(_burst)),
    ]));
  }
}

class _Header extends StatelessWidget {
  const _Header(this.now, this.off);
  final DateTime now;
  final bool off;
  @override
  Widget build(BuildContext context) {
    final home = liveMode(context.store.s, now) == LiveMode.home;
    // The picture is shown as it is, with no shade or fade; the words carry their own soft shadow.
    const shadow = [Shadow(color: Color(0x990E1416), blurRadius: 10), Shadow(color: Color(0x660E1416), blurRadius: 3)];
    Widget glass(Widget child, VoidCallback onTap, String label, {double? w, double h = 36}) => Tap(radius: 40, color: const Color(0x590E1416), label: label,
        border: Border.all(color: Palette.veilInk.withValues(alpha: off ? .6 : .35)), onTap: onTap, child: SizedBox(width: w, height: h, child: child));
    return SizedBox(height: 300, child: Stack(fit: StackFit.expand, children: [
      Greyed(off, child: Image.asset(headerFor(dayOf(now)), fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true)),
      Align(alignment: Alignment.topCenter, child: SafeArea(bottom: false, child: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Row(children: [
        Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          T('Om Shanti', Ty.head(24, 30).copyWith(shadows: shadow), Palette.veilInk), T(weekdayDMonth(now), Ty.label.copyWith(shadows: shadow), Palette.veilMuted)])),
        glass(Padding(padding: const EdgeInsets.fromLTRB(10, 0, 14, 0), child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(off ? Icons.power_settings_new : home ? Icons.home_outlined : Icons.apartment_outlined, size: 18, color: Palette.veilInk), gapW(6),
          T(off ? 'Off' : home ? 'Home' : 'Office', Ty.labelBold, Palette.veilInk)])), () => showModeSheet(context), 'Practice mode'),
        gapW(8),
        glass(const Icon(Icons.settings_outlined, size: 20, color: Palette.veilInk), () => openPage(context, const SettingsScreen()), 'Settings', w: 40, h: 40),
      ])))),
    ]));
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.done, this.total, this.seconds, this.waiting);
  final int done, total, seconds, waiting;
  @override
  Widget build(BuildContext context) {
    final c = context.c, min = seconds ~/ 60, all = total > 0 && done >= total;
    final line = total == 0 ? 'Turn on a drill and SMRITI will gently remind you.'
        : all ? '$min min in remembrance today. Every drill is complete.'
        : waiting > 0 ? '$min min in remembrance today. ${numberWord(waiting)} ${waiting == 1 ? 'drill is' : 'drills are'} waiting gently.' : '$min min in remembrance today.';
    return SCard(radius: 28, child: Row(children: [
      SizedBox.square(dimension: 104, child: CustomPaint(painter: RingPainter(total == 0 ? 0 : done / total, 8, c.surfaceSunk, all ? c.gold : c.primary, c.gold, dotRadius: 6.5, inset: 4),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [T('$done/$total', Ty.stat.copyWith(fontSize: 28, height: 30 / 28), c.ink, raw: true), T('today', ts(12, 18, w5), c.inkMuted)]))),
      gapW(20),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        T('Every remembrance counts', Ty.titleMd, c.ink), T(line, ts(14, 20), c.inkMuted),
        if (total >= 1 && total <= 12) Row(spacing: 6, children: [
          for (var i = 0; i < total; i++) Flexible(child: Container(constraints: const BoxConstraints(maxWidth: 22), height: 6, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3),
              color: all ? c.gold : i < done ? c.sage : i == done ? c.primary.withValues(alpha: .4) : c.hairline)))]),
      ])),
    ]));
  }
}

class _Next extends StatelessWidget {
  const _Next(this.d, this.eyebrow);
  final Drill d;
  final String eyebrow;
  @override
  Widget build(BuildContext context) {
    final c = context.c, music = musicOf(d.music), s = sceneOf(d.theme);
    return SCard(radius: 28, pad: const EdgeInsets.all(14), child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(width: 123, constraints: const BoxConstraints(minHeight: 150), decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), image: DecorationImage(image: AssetImage(s.poster), fit: BoxFit.cover))),
      gapW(16),
      Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow(eyebrow, color: c.primary, style: ts(13, 16, w6, 1.56)), gapH(4),
        T(d.name, Ty.head(22, 28), c.ink, max: 2),
        T('${d.duration} min${music.silent ? '' : ' · ${music.label}'}', Ty.label, c.inkMuted, max: 2),
        const Spacer(), gapH(10),
        SButton('Begin', () => beginDrill(context, d.id), icon: Icons.play_arrow_rounded),
      ]))),
    ])));
  }
}

class _Pending extends StatelessWidget {
  const _Pending(this.i, this.paused);
  final TodayItem i;
  final bool paused;
  @override
  Widget build(BuildContext context) {
    final c = context.c, d = i.drill, min = i.partialSec ~/ 60;
    final (note, col) = paused ? (lt('Paused while Smriti is off'), c.inkMuted) : switch (i.status) {
      RowStatus.missed => (tr(min > 0 ? '$min min so far · still here' : "Still here when you're ready"), c.clay),
      RowStatus.snoozed => (tr('Snoozed · back at ${fmtClock(fromMs(i.snoozeUntil))}'), c.goldInk),
      RowStatus.skipped => (tr('Skipped · start anytime'), c.inkMuted),
      _ => (min > 0 ? tr('$min min so far · reach 80% to complete') : '', c.goldInk),
    };
    return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(children: [
      Pic(sceneOf(d.theme).poster, w: 52, h: 64, radius: 12), gapW(14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        T(d.name, ts(15, 21, w6), c.ink), T('${fmtTime(d.minute)} · ${d.duration} min', Ty.label, c.inkMuted), if (note.isNotEmpty) T(note, Ty.label, col, raw: true)])),
      gapW(8), SButton('Start', () => beginDrill(context, d.id), kind: Btn.tonal, compact: true),
    ]));
  }
}

class _Completed extends StatelessWidget {
  const _Completed(this.done, this.st, this.today);
  final List<TodayItem> done;
  final AppState st;
  final DateTime today;
  @override
  Widget build(BuildContext context) {
    final c = context.c, min = st.completions.where((x) => x.date == today && x.full).fold(0, (n, x) => n + x.seconds) ~/ 60;
    return Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), decoration: BoxDecoration(color: c.sageContainer, borderRadius: BorderRadius.circular(20)), child: Column(spacing: 10, children: [
      Row(children: [IconDisc(Icons.check, c.sage, c.dark ? const Color(0xFF10231A) : Colors.white, size: 24, icons: 14), gapW(8),
        Expanded(child: T('Completed today', ts(15, 24, w6), c.ink)), T('${done.length} · $min min', Ty.labelBold, c.sage)]),
      for (final r in done)
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), decoration: BoxDecoration(color: c.surface.withValues(alpha: .72), borderRadius: BorderRadius.circular(14)), child: Row(children: [
          Pic(sceneOf(r.drill.theme).poster, w: 40, h: 40, radius: 20), gapW(12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(r.drill.name, ts(14, 22, w6), c.ink), T('${fmtTime(r.drill.minute)} · ${r.drill.duration} min', Ty.label, c.inkMuted)])),
          T('Done', Ty.labelBold, c.sage),
        ])),
    ]));
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked(this.p);
  final Perms p;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(radius: 12, color: c.errorContainer, onTap: () => Native.call('openPerm', p.notifications ? 'exactAlarms' : 'notifications'), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Row(children: [
      Icon(Icons.cancel_outlined, size: 16, color: c.onErrorContainer), gapW(8),
      Expanded(child: T(p.notifications ? 'Exact alarms are off. Reminders may not arrive.' : "Notifications are off. Drills can't reach you.", Ty.label, c.onErrorContainer)),
      T('Fix', Ty.labelBold.copyWith(decoration: TextDecoration.underline), c.onErrorContainer),
    ])));
  }
}

class _Direct extends StatelessWidget {
  const _Direct(this.store);
  final Store store;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SCard(color: c.goldContainer, pad: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      T('Let Home drills open full screen', Ty.titleMd, c.onGoldContainer),
      T('At drill time, your drill opens straight away, even while you\'re using the phone. Turn on "Display over other apps" ("Appear on top" on Samsung) for SMRITI.', Ty.label, c.onGoldContainer),
      gapH(10),
      Row(children: [SButton('Allow', () => Native.call('openPerm', 'directLaunch'), compact: true), gapW(8), SButton('Not now', () => store.prefs((p) => p.copyWith(directDismissed: true)), kind: Btn.text, compact: true)]),
    ]));
  }
}

class _Crash extends StatelessWidget {
  const _Crash(this.store);
  final Store store;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void end(String m) {
      Native.call(m);
      store.crashWaiting = false;
      store.update((s) => s);
    }
    return SCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      T('SMRITI closed unexpectedly', Ty.titleMd, c.ink), gapH(4),
      T('Send a report to help fix it? Your email app opens with the details filled in. Nothing about your drills is included.', Ty.body, c.inkMuted), gapH(12),
      Row(children: [SButton('Send report', () => end('crashSend')), gapW(10), SButton('Not now', () => end('crashDismiss'), kind: Btn.text)]),
    ]));
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.onOpen);
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SCard(radius: 28, pad: const EdgeInsets.all(28), child: Column(children: [
      const SmritiMark(84), gapH(18), T('Choose a drill to begin your day', Ty.titleMd, c.ink, align: TextAlign.center), gapH(6),
      T("Turn on a drill and SMRITI will gently remind you when it's time.", ts(14, 22), c.inkMuted, align: TextAlign.center), gapH(18),
      SButton('Open My Drills', onOpen, kind: Btn.tonal),
    ]));
  }
}

/// Home, Office or Auto, and Master Off. While Smriti is off it offers only one thing: turning it back on.
void showModeSheet(BuildContext context) => sheet(context, (_) => _ModeSheet(context));

class _ModeSheet extends StatefulWidget {
  const _ModeSheet(this.page);
  final BuildContext page;
  @override
  State<_ModeSheet> createState() => _ModeSheetState();
}

class _ModeSheetState extends State<_ModeSheet> {
  late PracticeMode _sel = context.readStore.s.prefs.mode;
  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.readStore, st = store.s, m = st.masterOff;
    void close() => Navigator.pop(context);
    if (m?.isOff(Clock.ms()) == true) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        T(lt('Smriti is off'), Ty.titleLg, c.ink, raw: true), T(m!.end != 0 ? lt('Off until {1}', whenText(m.end)) : lt('Off until you turn it back on'), Ty.body, c.inkMuted, raw: true), gapH(20),
        SButton(lt('Turn Smriti on'), () { store.turnOn(); close(); }, icon: Icons.power_settings_new, large: true),
      ]);
    }
    Widget opt(IconData i, String t, String d, PracticeMode v) => ModeOption(i, t, d, _sel == v, () => setState(() => _sel = v));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T('Practice mode', Ty.titleLg, c.ink), T('Choose how your next drills reach you.', Ty.body, c.inkMuted), gapH(18),
      opt(Icons.home_outlined, 'Home', store.ios ? 'Your drill opens full screen with its meditation video and music.' : "Opens full screen with your drill's video and music.", PracticeMode.HOME), gapH(10),
      opt(Icons.apartment_outlined, 'Office', 'A notification with a soft chime. The drill opens without sound.', PracticeMode.OFFICE), gapH(10),
      opt(Icons.date_range_outlined, 'Follow my office days', 'Office ${daysSummary(st.office.days)} · ${fmtHours(st.office.start, st.office.end)}', PracticeMode.AUTO), gapH(6),
      Align(alignment: Alignment.centerLeft, child: SButton('Edit office days', () { close(); openPage(widget.page, const OfficeDaysScreen()); }, kind: Btn.text, compact: true)),
      gapH(4), const RowLine(), gapH(12),
      ModeOption(Icons.power_settings_new, lt('Master Off'), lt('Pause everything, now or on dates you choose. For example, for Madhuban.'), false, () { close(); showMasterOffSheet(widget.page); }), gapH(12),
      SButton('Done', () { store.prefs((p) => p.copyWith(mode: _sel)); close(); }, large: true),
    ]);
  }
}
