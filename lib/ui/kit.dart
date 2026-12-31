import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/native.dart';
import '../data/time.dart';
import 'theme.dart';

const _trim = TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false, leadingDistribution: TextLeadingDistribution.proportional);

/// Every text in SMRITI, shown in the user's language. [raw] texts are shown as they are.
class T extends StatelessWidget {
  const T(this.text, this.style, this.color, {super.key, this.align, this.max, this.raw = false});
  final String text;
  final TextStyle style;
  final Color color;
  final TextAlign? align;
  final int? max;
  final bool raw;
  @override
  Widget build(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<PaletteScope>();   // redrawn when the language changes
    return Text(raw ? text : tr(text), style: style.copyWith(color: color), textAlign: align, maxLines: max,
        overflow: max == null ? null : TextOverflow.ellipsis, textHeightBehavior: _trim);
  }
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color, this.style, this.align});
  final String text;
  final Color? color;
  final TextStyle? style;
  final TextAlign? align;
  @override
  Widget build(BuildContext context) => T(tr(text).toUpperCase(), style ?? Ty.eyebrow, color ?? context.c.inkMuted, raw: true, align: align);
}

SizedBox gapH(double h) => SizedBox(height: h);
SizedBox gapW(double w) => SizedBox(width: w);

/// Rebuilds with the current time, every [seconds] while the app is open.
class NowBuilder extends StatefulWidget {
  const NowBuilder({super.key, required this.builder, this.seconds = 20});
  final Widget Function(BuildContext, DateTime) builder;
  final int seconds;
  @override
  State<NowBuilder> createState() => _NowBuilderState();
}

class _NowBuilderState extends State<NowBuilder> with WidgetsBindingObserver {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _t = Timer.periodic(Duration(seconds: widget.seconds), (_) => setState(() {}));
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }
  @override
  void dispose() {
    _t?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => widget.builder(context, Clock.now());
}

/// Something that can be tapped, clipped to its shape, with SMRITI's light haptic tick.
class Tap extends StatelessWidget {
  const Tap({super.key, required this.child, this.onTap, this.radius = 0, this.color, this.border, this.label, this.strong = false, this.quiet = false, this.shadow});
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final BoxBorder? border;
  final String? label;
  final bool strong, quiet;
  final List<BoxShadow>? shadow;
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    Widget w = Material(color: Colors.transparent, child: Ink(
        decoration: BoxDecoration(color: color, borderRadius: r, border: border, boxShadow: shadow),
        child: InkWell(borderRadius: r, onTap: onTap == null ? null : () {
          if (!quiet) strong ? Native.click() : Native.tick();
          onTap!();
        }, child: child)));
    return Semantics(button: onTap != null, label: label == null ? null : tr(label!), child: w);
  }
}

class SCard extends StatelessWidget {
  const SCard({super.key, required this.child, this.color, this.radius = 20, this.pad = const EdgeInsets.all(20), this.onTap});
  final Widget child;
  final Color? color;
  final double radius;
  final EdgeInsets pad;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c, r = BorderRadius.circular(radius);
    return DecoratedBox(
        decoration: BoxDecoration(borderRadius: r, boxShadow: c.dark ? null
            : const [BoxShadow(color: Color(0x143A2C18), blurRadius: 18, offset: Offset(0, 6)), BoxShadow(color: Color(0x0A3A2C18), blurRadius: 4)]),
        child: Material(color: color ?? c.surface, borderRadius: r, clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: Padding(padding: pad, child: SizedBox(width: double.infinity, child: child)))));
  }
}

class RowLine extends StatelessWidget {
  const RowLine({super.key});
  @override
  Widget build(BuildContext context) => Container(height: 1, color: context.c.hairline);
}

class IconDisc extends StatelessWidget {
  const IconDisc(this.icon, this.bg, this.tint, {super.key, this.size = 40, this.icons = 20});
  final IconData icon;
  final Color bg, tint;
  final double size, icons;
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: bg), child: Icon(icon, size: icons, color: tint));
}

enum Btn { filled, tonal, outlined, text, immersive }

class SButton extends StatelessWidget {
  const SButton(this.text, this.onTap, {super.key, this.kind = Btn.filled, this.icon, this.large = false, this.compact = false, this.enabled = true, this.fill = false});
  final String text;
  final VoidCallback onTap;
  final Btn kind;
  final IconData? icon;
  final bool large, compact, enabled, fill;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (bg, fg) = switch (kind) {
      Btn.filled => (c.primary, c.onPrimary),
      Btn.tonal => (c.primaryContainer, c.onPrimaryContainer),
      Btn.immersive => (Palette.veilInk, const Color(0xFF1F2624)),
      _ => (Colors.transparent, c.primary),
    };
    final tint = enabled ? fg : fg.withValues(alpha: .7);
    final h = large ? 52.0 : compact ? 34.0 : 44.0;
    final w = Tap(
        radius: 40, color: enabled || bg == Colors.transparent ? bg : bg.withValues(alpha: .38), onTap: enabled ? onTap : null,
        strong: kind == Btn.filled || kind == Btn.immersive, border: kind == Btn.outlined ? Border.all(color: c.outline) : null,
        child: ConstrainedBox(constraints: BoxConstraints(minHeight: h), child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 22),
            child: Row(mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, size: 18, color: tint), gapW(8)],
              Flexible(child: T(text, compact ? Ty.labelBold : Ty.labelLg, tint, align: TextAlign.center)),
            ]))));
    return w;
  }
}

class SelectChip extends StatelessWidget {
  const SelectChip(this.text, this.selected, this.onTap, {super.key, this.count});
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final c = context.c, fg = selected ? c.onPrimaryContainer : c.ink;
    return Tap(radius: 18, color: selected ? c.primaryContainer : null, border: Border.all(color: selected ? c.primaryContainer : c.outline), onTap: onTap,
        child: SizedBox(height: 34, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (selected) ...[Icon(Icons.check, size: 16, color: fg), gapW(4)],
          T(text, Ty.label, fg),
          if (count != null) ...[gapW(8), T('$count', Ty.label.copyWith(fontSize: 12), fg.withValues(alpha: .65), raw: true)],
        ]))));
  }
}

class SSwitch extends StatelessWidget {
  const SSwitch(this.on, this.onChange, {super.key});
  final bool on;
  final ValueChanged<bool> onChange;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    WidgetStateProperty<T1> st<T1>(T1 a, T1 b) => WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? a : b);
    return Switch(value: on, onChanged: (v) { Native.tick(); onChange(v); }, thumbColor: st(c.onPrimary, c.outline), trackColor: st(c.primary, c.surfaceHigh),
        trackOutlineColor: st(c.primary, c.outline));
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow(this.label, this.desc, this.on, this.onChange, {super.key});
  final String label;
  final String? desc;
  final bool on;
  final ValueChanged<bool> onChange;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(onTap: () { Native.tick(); onChange(!on); }, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(label, ts(16, 22), c.ink), if (desc != null) T(desc!, Ty.label, c.inkMuted)])),
      gapW(8), SSwitch(on, onChange),
    ])));
  }
}

/// M T W T F S S circular toggles.
class DayCircles extends StatelessWidget {
  const DayCircles(this.days, this.onToggle, {super.key, this.size = 40});
  final int days;
  final ValueChanged<int> onToggle;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      for (var i = 0; i < 7; i++)
        () {
          final on = days & (1 << i) != 0;
          return Tap(radius: size, color: on ? c.primary : null, border: Border.all(color: on ? c.primary : c.outline), onTap: () => onToggle(i), label: longDays[i],
              child: SizedBox(width: size, height: size, child: Center(child: T(letterDays[i], Ty.labelBold, on ? c.onPrimary : c.ink, raw: true))));
        }(),
    ]);
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(children: [Expanded(child: Eyebrow(text)), if (trailing != null) T(trailing!, Ty.label, context.c.inkMuted)]));
}

class SettingRow extends StatelessWidget {
  const SettingRow(this.label, {super.key, this.desc, this.value, this.valueIcon, this.chevron = true, this.onTap, this.rawValue = false});
  final String label;
  final String? desc, value;
  final IconData? valueIcon;
  final bool chevron, rawValue;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(label, ts(16, 22), c.ink), if (desc != null) T(desc!, Ty.label, c.inkMuted)])),
      gapW(8),
      if (valueIcon != null) ...[Icon(valueIcon, size: 16, color: c.inkMuted), gapW(4)],
      if (value != null) T(value!, Ty.label, c.inkMuted, raw: rawValue),
      if (chevron && onTap != null) Icon(Icons.keyboard_arrow_right, color: c.inkMuted),
    ])));
  }
}

class PickerField extends StatelessWidget {
  const PickerField(this.value, this.onTap, {super.key, this.label, this.icon});
  final String value;
  final VoidCallback onTap;
  final String? label;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(radius: 12, color: c.surfaceSunk, border: Border.all(color: c.outline.withValues(alpha: .6)), onTap: onTap, child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (label != null) T(label!, Ty.label, c.inkMuted),
      Row(children: [if (icon != null) ...[Icon(icon, size: 18, color: c.inkMuted), gapW(8)], Expanded(child: T(value, Ty.bodyLg, c.ink))]),
    ])));
  }
}

class TopBar extends StatelessWidget {
  const TopBar(this.title, {super.key, this.sub, this.actions = const [], this.close = false, this.size = 24, this.onBack});
  final String title;
  final String? sub;
  final List<Widget> actions;
  final bool close;
  final double size;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SafeArea(bottom: false, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 60), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Row(children: [
      IconButton(tooltip: tr(close ? 'Close' : 'Back'), onPressed: onBack ?? () => Navigator.of(context).maybePop(), icon: Icon(close ? Icons.close : Icons.arrow_back, color: c.ink)),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        T(title, sub == null ? Ty.head(size, size * 1.25) : ts(19, 28, w6), c.ink), if (sub != null) T(sub!, Ty.label, c.inkMuted)])),
      ...actions,
    ]))));
  }
}

/// The app's page: canvas, optional fixed bar and footer, and a scrolling column between them.
class Page1 extends StatelessWidget {
  const Page1({super.key, this.bar, required this.children, this.footer, this.pad = const EdgeInsets.symmetric(horizontal: 20)});
  final Widget? bar, footer;
  final List<Widget> children;
  final EdgeInsets pad;
  @override
  Widget build(BuildContext context) {
    final b = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(color: context.c.canvas, child: Material(color: Colors.transparent, child: Column(children: [
      ?bar,
      Expanded(child: SingleChildScrollView(padding: pad.copyWith(bottom: pad.bottom + (footer == null ? b : 0)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
      if (footer != null) Padding(padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + b), child: footer),
    ])));
  }
}

/// Gold card with concentric rings in its corner: Murli points and affirmations.
class PointCard extends StatelessWidget {
  const PointCard(this.text, this.eyebrow, {super.key});
  final String text, eyebrow;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ClipRRect(borderRadius: BorderRadius.circular(20), child: ColoredBox(color: c.goldContainer, child: Stack(children: [
      Positioned(top: -34, right: -34, child: CustomPaint(size: const Size(116, 116), painter: _Rings(c.gold))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 18), child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow(eyebrow, color: c.goldInk), gapH(6),
        Padding(padding: const EdgeInsets.only(right: 36), child: T(text, Ty.murli, c.onGoldContainer, raw: true)),
      ]))),
    ])));
  }
}

class _Rings extends CustomPainter {
  _Rings(this.gold);
  final Color gold;
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero), u = s.shortestSide / 100;
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2;
    canvas.drawCircle(o, 46 * u, p..color = gold.withValues(alpha: .45));
    canvas.drawCircle(o, 31 * u, p..color = gold.withValues(alpha: .6));
    canvas.drawCircle(o, 8 * u, Paint()..color = gold);
  }
  @override
  bool shouldRepaint(_Rings old) => old.gold != gold;
}

/// The point of light: gold core on gold, teal rings.
class SmritiMark extends StatelessWidget {
  const SmritiMark(this.size, {super.key});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _Mark());
}

class _Mark extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero), r = s.shortestSide / 2, sw = math.max(1.0, r * .03);
    void ring(double rad, double w, Color c) => canvas.drawCircle(o, rad, Paint()..style = PaintingStyle.stroke..strokeWidth = w..color = c);
    ring(r - sw, sw, const Color(0x737D857F));
    ring(r * .74, sw * 1.4, const Color(0xBF2C6A66));
    ring(r * .5, sw * 1.7, const Color(0xFF2C6A66));
    canvas.drawCircle(o, r * .33, Paint()..color = const Color(0xFFF6E6C4));
    canvas.drawCircle(o, r * .15, Paint()..color = const Color(0xFFB8862B));
  }
  @override
  bool shouldRepaint(_Mark old) => false;
}

/// A progress ring with a dot at the end of its arc.
class RingPainter extends CustomPainter {
  RingPainter(this.value, this.stroke, this.track, this.arc, this.dot, {this.dotRadius, this.dotEdge, this.inset = 0, this.always = false});
  final double value, stroke, inset;
  final Color track, arc, dot;
  final double? dotRadius;
  final Color? dotEdge;
  final bool always;
  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero), r = s.shortestSide / 2 - stroke / 2 - inset, rect = Rect.fromCircle(center: o, radius: r);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke;
    canvas.drawCircle(o, r, p..color = track);
    if (value > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, p..color = arc..strokeCap = StrokeCap.round);
    if (value > 0 || always) {
      final a = math.pi * 2 * value - math.pi / 2, k = o + Offset(math.cos(a), math.sin(a)) * r, dr = dotRadius ?? stroke * .62;
      canvas.drawCircle(k, dr, Paint()..color = dot);
      if (dotEdge != null) canvas.drawCircle(k, dr, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = dotEdge!);
    }
  }
  @override
  bool shouldRepaint(RingPainter old) => old.value != value || old.arc != arc || old.track != track;
}

/// Greys a part of the screen a little (Master Off: the app looks resting).
class Greyed extends StatelessWidget {
  const Greyed(this.on, {super.key, required this.child});
  final bool on;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    const s = .25, r = .213 * (1 - s), g = .715 * (1 - s), b = .072 * (1 - s);
    return Opacity(opacity: .85, child: ColorFiltered(colorFilter: const ColorFilter.matrix([r + s, g, b, 0, 0, r, g + s, b, 0, 0, r, g, b + s, 0, 0, 0, 0, 0, 1, 0]), child: child));
  }
}

// ---------- sheets, dialogs, messages ----------

Future<R?> sheet<R>(BuildContext context, Widget Function(BuildContext) body, {double side = 24}) => showModalBottomSheet<R>(context: context, isScrollControlled: true, useSafeArea: true,
    builder: (x) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(x).bottom), child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(side, 0, side, 20 + MediaQuery.paddingOf(x).bottom), child: body(x))));

Future<int?> pickTime(BuildContext context, int initial) async {
  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      helpText: '', cancelText: tr('Cancel'), confirmText: tr('OK'), hourLabelText: '', minuteLabelText: '',
      builder: (x, child) => MediaQuery(data: MediaQuery.of(x).copyWith(alwaysUse24HourFormat: false, textScaler: TextScaler.noScaling), child: child!));
  return t == null ? null : t.hour * 60 + t.minute;
}

Future<void> dialog(BuildContext context, {required String title, required Widget Function(BuildContext) body, required List<Widget> Function(BuildContext) actions}) => showDialog(context: context,
    builder: (x) => AlertDialog(title: T(title, Ty.titleLg, x.c.ink), content: body(x), actions: actions(x)));

Widget textButton(BuildContext context, String label, VoidCallback onTap, {Color? color}) =>
    TextButton(onPressed: onTap, child: T(label, Ty.labelLg, color ?? context.c.primary));

/// A short message at the foot of the screen, with an optional action.
void toast(BuildContext context, String text, {String? action, VoidCallback? onAction}) {
  final c = context.c;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: T(text, Ty.body, c.canvas, raw: true), backgroundColor: c.ink, behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 4), persist: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        action: action == null ? null : SnackBarAction(label: tr(action), textColor: c.gold, onPressed: onAction ?? () {})));
}

class RadioDot extends StatelessWidget {
  const RadioDot(this.on, {super.key, this.size = 20});
  final bool on;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: on ? c.primary : c.outline)),
        child: on ? Container(width: size / 2, height: size / 2, decoration: BoxDecoration(shape: BoxShape.circle, color: c.primary)) : null);
  }
}

class RadioLine extends StatelessWidget {
  const RadioLine(this.label, this.on, this.onTap, {super.key, this.raw = false});
  final String label;
  final bool on, raw;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(borderRadius: BorderRadius.circular(12), onTap: () { Native.tick(); onTap(); },
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [RadioDot(on), gapW(12), Expanded(child: T(label, ts(16, 22), context.c.ink, raw: raw))])));
}

/// Two- or three-way segmented switch.
class Segmented extends StatelessWidget {
  const Segmented(this.options, this.selected, this.onSelect, {super.key, this.dotOn = -1, this.height = 46});
  final List<String> options;
  final int selected, dotOn;
  final ValueChanged<int> onSelect;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(height: height, padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: c.dark ? c.surface : c.surfaceSunk, borderRadius: BorderRadius.circular(40)), child: Row(children: [
      for (final (i, label) in options.indexed)
        Expanded(child: Tap(radius: 40, color: i == selected ? (c.dark ? c.canvas : c.surface) : null, onTap: () => onSelect(i), child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
          T(label, ts(15, 20, i == selected ? w6 : w5), i == selected ? c.ink : c.inkMuted),
          if (i == dotOn) ...[gapW(6), Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: c.gold))],
        ])))),
    ]));
  }
}

/// A picture cropped to fill its box.
class Pic extends StatelessWidget {
  const Pic(this.asset, {super.key, this.w, this.h, this.radius = 0, this.focus = 0});
  final String asset;
  final double? w, h;
  final double radius, focus;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(radius),
      child: Image.asset(asset, width: w, height: h, fit: BoxFit.cover, alignment: Alignment(0, focus), gaplessPlayback: true, excludeFromSemantics: true));
}

class PermIcon {
  static const done = Icons.check_circle_outline, attention = Icons.error_outline, blocked = Icons.cancel_outlined;
}

/// A large radio card: mode, language.
class ModeOption extends StatelessWidget {
  const ModeOption(this.icon, this.title, this.desc, this.on, this.onTap, {super.key});
  final IconData icon;
  final String title, desc;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(radius: 20, quiet: true, onTap: onTap, color: on ? c.primaryContainer.withValues(alpha: c.dark ? .5 : .35) : null,
        border: Border.all(width: on ? 1.5 : 1, color: on ? c.primary : c.outline.withValues(alpha: .7)),
        child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconDisc(icon, on ? c.primaryContainer : c.surfaceHigh, on ? c.onPrimaryContainer : c.ink, size: 36, icons: 18),
          gapW(14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(title, ts(16, 24, w6), c.ink), T(desc, ts(13, 19, w5), c.inkMuted)])),
          gapW(10),
          Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? c.primary : null, border: Border.all(width: 1.5, color: on ? c.primary : c.outline)),
              child: on ? Icon(Icons.check, size: 14, color: c.onPrimary) : null),
        ])));
  }
}
