import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/logic.dart';
import '../data/media.dart';
import '../data/models.dart';
import '../data/plan.dart';
import '../data/time.dart';
import 'kit.dart';
import 'theme.dart';

const _quick = [15, 30, 60, 120, 180, 240];

String fmtInterval(int m) {
  final h = m ~/ 60, x = m % 60;
  return h == 0 ? '$x min' : x == 0 ? (h == 1 ? '1 hour' : '$h hours') : '$h hr $x min';
}

/// What is ringing inside the app now: "test" (whole rings with the chosen gap) or a bell's key (one ring).
class _Player extends ValueNotifier<String?> {
  _Player() : super(null) {
    _off = Native.on('audioEnded', (k) { if (k == 'bell') value = null; });
  }
  late final void Function() _off;
  void toggle(String tag, String sound, int rings, int gap) {
    if (value == tag) return stop();
    Native.call('bellPlay', {'sound': sound, 'rings': rings, 'gap': gap});
    value = tag;
  }
  void stop() {
    Native.call('bellStop');
    value = null;
  }
  @override
  void dispose() {
    _off();
    Native.call('bellStop');
    super.dispose();
  }
}

class BellsScreen extends StatefulWidget {
  const BellsScreen({super.key});
  @override
  State<BellsScreen> createState() => _BellsScreenState();
}

class _BellsScreenState extends State<BellsScreen> with WidgetsBindingObserver {
  final _p = _Player();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _p.value != null) _p.stop();
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _p.dispose();
    super.dispose();
  }

  /// Turning the bells on or off is confirmed first, so a stray tap does not change them.
  void _confirm(bool on, bool off) {
    final store = context.readStore, b = store.s.bells, every = tr(fmtInterval(b.interval));
    final line = !on ? lt('The bells stop until you turn them on again. Your bell settings are kept.')
        : lt(b.quiet ? 'A soft bell will ring every {1}, outside your quiet hours.' : 'A soft bell will ring every {1}.', every);
    showDialog(context: context, builder: (x) => AlertDialog(title: T(lt(on ? 'Turn on Smriti Bells?' : 'Turn off Smriti Bells?'), Ty.titleLg, x.c.ink, raw: true),
        content: T(on && off ? '$line\n\n${lt('Smriti is off right now, so the bells start when it is back on.')}' : line, Ty.body, x.c.inkMuted, raw: true),
        actions: [textButton(x, lt('Cancel'), () => Navigator.pop(x)), textButton(x, lt(on ? 'Turn on' : 'Turn off'), () { store.bells((p) => p.copyWith(enabled: on)); if (!on) _p.stop(); Navigator.pop(x); })]));
  }

  void _sheet(Widget Function(BuildContext, Store, BellPrefs) body, String title, String sub) => sheet(context, side: 20, (x) {
        final store = x.store;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [T(title, Ty.titleLg, x.c.ink), T(sub, ts(14, 22), x.c.inkMuted), gapH(14),
          ValueListenableBuilder(valueListenable: _p, builder: (x, _, _) => body(x, store, store.s.bells)), gapH(18), SButton('Done', () => Navigator.pop(x), large: true)]);
      }).whenComplete(() { if (_p.value != null) _p.stop(); });

  Widget _hear(String label, BellPrefs b) => SButton(_p.value == 'test' ? 'Stop' : label, () => _p.toggle('test', b.sound, b.rings, b.gap), kind: Btn.tonal, icon: _p.value == 'test' ? Icons.stop_rounded : Icons.play_arrow_rounded);

  @override
  Widget build(BuildContext context) => NowBuilder(builder: (context, now) {
        final c = context.c, store = context.store, st = store.s, b = st.bells, off = st.masterOff?.isOff(now.millisecondsSinceEpoch) ?? false;
        final next = nextBell(b, now), pill = Ty.labelBold;
        Widget chip(Color bg, Color fg, Color ink, String t, {bool raw = false}) => Container(margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.fromLTRB(8, 6, 12, 6), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.schedule, size: 18, color: fg), gapW(6), Flexible(child: T(t, pill, ink, raw: raw))]));
        Widget line(IconData i, String t, String v, VoidCallback f, {bool on = true}) => InkWell(onTap: b.enabled && on ? () { Native.tick(); f(); } : null, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(12)), child: Icon(i, size: 22, color: c.onPrimaryContainer)), gapW(14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(t, ts(16, 22, w5), c.ink), T(v, ts(15, 22, w6), c.primary)])), Icon(Icons.keyboard_arrow_right, color: c.inkSubtle)])));
        final fits = iosRings(b, b.rings);
        return ColoredBox(color: c.canvas, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), child: SafeArea(bottom: false, child: ValueListenableBuilder(valueListenable: _p, builder: (_, playing, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          T('Gentle reminders, no interruptions', ts(14, 22), c.inkMuted), T('Smriti Bells', Ty.headline, c.ink), gapH(14),
          SCard(radius: 28, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [_BellDisc(b.enabled, playing == 'test'), gapW(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('मैं शान्त आत्मा हूँ', ts(22, 30, w6), c.ink, raw: true), T('I am a peaceful soul', ts(14, 22), c.inkMuted)]))]), gapH(14),
            T('A soft bell rings at your chosen interval. Pause for a moment and remember who you are. No screen opens, nothing to tap.', Ty.body, c.inkMuted),
            if (b.enabled && off) chip(c.surfaceSunk, c.inkMuted, c.inkMuted, lt('Paused · Smriti is off'), raw: true)
            else if (next != null) chip(c.goldContainer, c.goldInk, c.onGoldContainer, 'Next bell ${dayOf(next) != dayOf(now) ? 'tomorrow ' : ''}at ${fmtClock(next)} · ${liveMode(st, next) == LiveMode.office ? 'rings once (Office mode)' : 'rings ${b.rings}×'}'),
            gapH(16), const RowLine(), gapH(14),
            Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('Smriti Bells', Ty.titleMd, c.ink), T(b.enabled ? 'On · every ${fmtInterval(b.interval)}' : 'Off', ts(14, 22, b.enabled ? w6 : FontWeight.w400), b.enabled ? c.goldInk : c.inkMuted)])), SSwitch(b.enabled, (on) => _confirm(on, off))]),
          ])),
          const SectionLabel('Bell settings'),
          Opacity(opacity: b.enabled ? 1 : .45, child: SCard(pad: EdgeInsets.zero, child: Column(children: [
            line(Icons.music_note_outlined, 'Bell sound', bellOf(b.sound).label, _sound), const RowLine(),
            line(Icons.update, 'Interval', 'Every ${fmtInterval(b.interval)}', _interval), const RowLine(),
            line(Icons.notifications_outlined, 'Rings each time', '${b.rings} ${b.rings == 1 ? 'time' : 'times'}', _rings), const RowLine(),
            line(Icons.timer_outlined, 'Gap between rings', '${b.gap} sec', _gap, on: b.rings > 1), const RowLine(),
            line(Icons.bedtime_outlined, 'Quiet at night', b.quiet ? fmtHours(b.quietFrom, b.quietTo) : 'Off · bells ring all night', _quiet)]))),
          gapH(16),
          if (b.enabled) ...[
            _hear('Test bell', b),
            _Hint('Plays like a notification sound, even when SMRITI is closed. In Office mode it rings just once, stays quiet when your phone is on silent or Do Not Disturb, and gives way to a drill that rings at the same time.'),
            if (store.ios && fits < b.rings) _Hint(trf('iPhone limits a notification sound to 30 seconds, so this bell rings {n} times when SMRITI is closed.', {'n': fits}), raw: true),
            if (!store.ios && !store.perms.exactAlarms) _Hint('To hear every ring on time, allow "Alarms & reminders" for SMRITI (Settings › Permission health). Without it the bell rings once.'),
          ] else const _Hint('Turn on Smriti Bells to choose the sound, interval and number of rings.'),
        ])))));
      });

  void _sound() => _sheet((x, store, b) => Column(children: [for (final (i, s) in bellSounds.indexed) ...[if (i > 0) const RowLine(), InkWell(onTap: () { Native.tick(); store.bells((p) => p.copyWith(sound: s.key)); }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
        Padding(padding: const EdgeInsets.all(8), child: RadioDot(b.sound == s.key)), gapW(4), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(s.label, ts(16, 22, b.sound == s.key ? w6 : FontWeight.w400), x.c.ink), T(s.description, Ty.label, x.c.inkMuted)])),
        IconButton(tooltip: tr(_p.value == s.key ? 'Stop' : 'Play'), onPressed: () { store.bells((p) => p.copyWith(sound: s.key)); _p.toggle(s.key, s.key, 1, 1); }, icon: Container(width: 40, height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: _p.value == s.key ? x.c.primaryContainer : x.c.surface, border: Border.all(color: _p.value == s.key ? x.c.primaryContainer : x.c.outline)), child: Icon(_p.value == s.key ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 20, color: x.c.primary)))])))]]), 'Bell sound', 'Tap ▶ to listen.');

  void _interval() {
    var custom = !_quick.contains(context.readStore.s.bells.interval);
    _sheet((x, store, b) => StatefulBuilder(builder: (x, set) {
      void to(int m) => store.bells((p) => p.copyWith(interval: math.max(10, m)));
      final h = b.interval ~/ 60, m = b.interval % 60, next = nextBell(b, Clock.now());
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [for (final q in _quick) SelectChip(fmtInterval(q), !custom && b.interval == q, () { set(() => custom = false); to(q); }), SelectChip('Custom', custom, () { set(() => custom = true); if (_quick.contains(b.interval)) to(90); })]),
        if (custom) ...[gapH(12), Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: x.c.surfaceSunk, borderRadius: BorderRadius.circular(16)), child: Row(children: [
          Expanded(child: _Stepper('Hours', '$h', h > 0, h < 12, () => to((h - 1) * 60 + m), () => to((h + 1) * 60 + m > 720 ? 720 : (h + 1) * 60 + m))), Expanded(child: _Stepper('Minutes', m.toString().padLeft(2, '0'), b.interval > 10 && m > 0, m < 55 && h < 12, () => to(b.interval - 5), () => to(b.interval + 5)))])),
          if (next != null) Padding(padding: const EdgeInsets.only(top: 10), child: T('Every ${fmtInterval(b.interval)} · next at ${fmtClock(next)}', Ty.label, x.c.inkMuted, align: TextAlign.center))],
      ]);
    }), 'Ring every', 'Bells line up with the clock: every 1 hour rings on the hour.');
  }

  void _rings() => _sheet((x, store, b) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [_RoundStep(Icons.remove_rounded, 'Fewer rings', b.rings > 1, () => store.bells((p) => p.copyWith(rings: p.rings - 1))),
          SizedBox(width: 96, child: T('${b.rings}', ts(56, 60, w6), x.c.ink, align: TextAlign.center, raw: true)), _RoundStep(Icons.add_rounded, 'More rings', b.rings < 10, () => store.bells((p) => p.copyWith(rings: p.rings + 1)))])),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < b.rings; i++) Icon(Icons.notifications_rounded, size: 21, color: x.c.gold)]), gapH(6),
        T(b.rings == 1 ? 'The bell rings once, all the way to its end.' : 'Each ring plays to its end, then ${b.gap} sec of silence before the next.', Ty.label, x.c.inkMuted, align: TextAlign.center), gapH(14), _hear('Hear ${b.rings} ${b.rings == 1 ? 'ring' : 'rings'}', b)]), 'Rings each time', 'How many times the bell rings at every reminder.');

  void _gap() => _sheet((x, store, b) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [for (var g = 1; g <= 7; g++) SelectChip('$g sec', b.gap == g, () => store.bells((p) => p.copyWith(gap: g)))]), gapH(12),
        T('${b.rings} ${b.rings == 1 ? 'ring' : 'rings'} of ${bellOf(b.sound).label} take about ${bellTotalMs(b) ~/ 1000} sec in all.', Ty.label, x.c.inkMuted, align: TextAlign.center), gapH(14), _hear('Hear it', b)]), 'Gap between rings', 'Each ring plays to its very end. This is the pause before the next ring.');

  void _quiet() => _sheet((x, store, b) {
        Widget box(String l, int v, void Function(int) set) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(l, Ty.label, x.c.inkMuted), gapH(6), Tap(radius: 12, color: x.c.surface, border: Border.all(color: x.c.outline), onTap: b.quiet ? () async { final m = await pickTime(x, v); if (m != null) set(m); } : null,
            child: SizedBox(height: 48, width: double.infinity, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Align(alignment: Alignment.centerLeft, child: T(fmtTime(v), ts(16, 22), x.c.ink)))))]));
        return Column(children: [Row(children: [Expanded(child: T('Pause bells at night', ts(16, 22), x.c.ink)), SSwitch(b.quiet, (on) => store.bells((p) => p.copyWith(quiet: on)))]), gapH(12),
          Opacity(opacity: b.quiet ? 1 : .45, child: Row(spacing: 12, children: [box('From', b.quietFrom, (m) => store.bells((p) => p.copyWith(quietFrom: m))), box('Until', b.quietTo, (m) => store.bells((p) => p.copyWith(quietTo: m)))]))]);
      }, 'Quiet at night', 'No bells while you sleep. They start again in the morning.');
}

class _BellDisc extends StatefulWidget {
  const _BellDisc(this.on, this.ringing);
  final bool on, ringing;
  @override
  State<_BellDisc> createState() => _BellDiscState();
}

class _BellDiscState extends State<_BellDisc> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 500), value: .5);
  @override
  void didUpdateWidget(_BellDisc old) {
    super.didUpdateWidget(old);
    if (widget.ringing != old.ringing) widget.ringing ? _a.repeat(reverse: true) : (_a..stop()..value = .5);
  }
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget disc(double s, Color col, [Widget? w]) => Container(width: s, height: s, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: col), child: w);
    final bell = disc(64, widget.on ? c.gold : c.surfaceSunk, AnimatedBuilder(animation: _a, builder: (_, w) => Transform.rotate(angle: (_a.value - .5) * .49, child: w), child: Icon(Icons.notifications_active_rounded, size: 34, color: widget.on ? Palette.veilInk : c.inkSubtle)));
    return widget.on ? disc(96, c.gold.withValues(alpha: .08), disc(80, c.gold.withValues(alpha: .18), bell)) : SizedBox.square(dimension: 96, child: Center(child: bell));
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.raw = false});
  final String text;
  final bool raw;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.info_outline, size: 18, color: context.c.inkSubtle), gapW(8), Expanded(child: T(text, ts(14, 20), context.c.inkMuted, raw: raw))]));
}

class _RoundStep extends StatelessWidget {
  const _RoundStep(this.icon, this.label, this.on, this.onTap, {this.small = false});
  final IconData icon;
  final String label;
  final bool on, small;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Opacity(opacity: on ? 1 : .35, child: Tap(radius: 28, label: label, color: context.c.surface, border: Border.all(color: context.c.outline), onTap: on ? onTap : null,
      child: SizedBox.square(dimension: small ? 40 : 56, child: Icon(icon, size: small ? 20 : 28, color: context.c.ink))));
}

class _Stepper extends StatelessWidget {
  const _Stepper(this.label, this.value, this.canDown, this.canUp, this.down, this.up);
  final String label, value;
  final bool canDown, canUp;
  final VoidCallback down, up;
  @override
  Widget build(BuildContext context) => Column(children: [T(label, Ty.label, context.c.inkMuted), gapH(6), Row(mainAxisAlignment: MainAxisAlignment.center, children: [
    _RoundStep(Icons.remove_rounded, 'Fewer', canDown, down, small: true), SizedBox(width: 44, child: T(value, ts(24, 30, w6), context.c.ink, align: TextAlign.center, raw: true)), _RoundStep(Icons.add_rounded, 'More', canUp, up, small: true)])]);
}
