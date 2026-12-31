import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/content.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/history.dart';
import '../data/logic.dart';
import '../data/time.dart';
import 'drills.dart';
import 'kit.dart';
import 'settings.dart';
import 'theme.dart';

String hm(int sec) {
  final m = (sec + 30) ~/ 60;
  return m < 60 ? '${m}m' : '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
}

class _Gold {
  _Gold(Palette c)
      : text = c.dark ? const Color(0xFFFFF1C9) : const Color(0xFF3A2606), sub = c.dark ? const Color(0xFFD8CDB4) : const Color(0xFF5A4416), gold = c.dark ? const Color(0xFFE7C27C) : const Color(0xFF9A6E1E),
        teal = c.dark ? const Color(0xFF8FD0C8) : const Color(0xFF2C6A66), green = c.dark ? const Color(0xFF9CCFA7) : const Color(0xFF2E7D4F);
  final Color text, sub, gold, teal, green;
}

const _barGold = [Color(0xFFF3D58E), Color(0xFFB8862B)], _barDone = [Color(0xFF8C7240), Color(0xFF8C7240)];
final _eb = ts(11, 15, w6, 1.1);
String _days(int n) => '$n ${n == 1 ? 'day' : 'days'}';

class _GoldCard extends StatelessWidget {
  const _GoldCard({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final d = context.c.dark, r = BorderRadius.circular(24);
    return Material(color: Colors.transparent, child: Ink(decoration: BoxDecoration(borderRadius: r, border: Border.all(color: d ? const Color(0x73E7C27C) : const Color(0x80C99A3A)),
        gradient: RadialGradient(center: Alignment.topRight, radius: 1.6, colors: d ? const [Color(0xFF4A3814), Color(0xFF2A1F0E), Color(0xFF1A140A)] : const [Color(0xFFFFF6DE), Color(0xFFFBEFD2), Color(0xFFF5E3B8)])),
        child: InkWell(borderRadius: r, onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16), child: SizedBox(width: double.infinity, child: child)))));
  }
}

class _Soul extends CustomPainter {
  _Soul(this.g);
  final Color g;
  @override
  void paint(Canvas k, Size s) {
    final o = s.center(Offset.zero), u = s.shortestSide / 100;
    void ring(double r, double w, double a) => k.drawCircle(o, r * u, Paint()..style = PaintingStyle.stroke..strokeWidth = w * u..color = g.withValues(alpha: a));
    ring(44, 1, .2);
    ring(31, 1.3, .45);
    k.drawCircle(o, 26 * u, Paint()..shader = RadialGradient(stops: const [0, .22, .55, 1], colors: [const Color(0xFFFFF8E4), const Color(0xF2F6E3BC), g.withValues(alpha: .28), g.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: 26 * u)));
    k.drawCircle(o, 5.5 * u, Paint()..color = const Color(0xFFFFF8E4));
  }
  @override
  bool shouldRepaint(_Soul old) => old.g != g;
}

class _Ring extends StatelessWidget {
  const _Ring(this.done, this.total, this.size, this.stroke);
  final int done, total;
  final double size, stroke;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(label: '$done of $total drills done', excludeSemantics: true, child: SizedBox.square(dimension: size, child: CustomPaint(
        painter: RingPainter(total == 0 ? 0 : (done / total).clamp(0, 1).toDouble(), stroke, c.dark ? const Color(0xFF3A3324) : const Color(0xFFEADFC6), const Color(0xFFE7C27C), const Color(0xFFFFF8E4), dotEdge: const Color(0xFFE7C27C), always: true),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [T('$done/$total', ts(size * .24, size * .28, w6), c.ink, raw: true), T('drills', ts(math.max(10, size * .1), math.max(13, size * .13), w5), c.inkMuted)]))));
  }
}

class _DrillRow extends StatelessWidget {
  const _DrillRow(this.r, this.today, this.past);
  final DayDrill r;
  final bool today, past;
  @override
  Widget build(BuildContext context) {
    final c = context.c, g = _Gold(c);
    return Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [
      Opacity(opacity: r.done ? 1 : .5, child: DrillThumb(r.theme, w: 34, h: 34, radius: 17)), gapW(12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(r.name, ts(15, 22, w6), r.done ? c.ink : c.inkMuted, max: 1), T('${fmtTime(r.minute)} · ${r.minutes} min', Ty.label, c.inkMuted)])),
      if (r.done && !today) Icon(Icons.check_rounded, size: 20, color: g.green) else T(r.done ? 'Done' : today && !past ? fmtTime(r.minute) : 'Not done', Ty.labelBold, r.done ? g.green : c.inkMuted)]));
  }
}

String _headline(DaySummary d) => d.rest ? 'Rest day' : d.complete ? 'Every drill is complete' : d.done == 0 ? 'Your first drill is waiting' : d.scheduled - d.done == 1 ? 'One drill to go' : '${d.scheduled - d.done} drills to go';

/// Purusharth Journey (till date), Today's Purusharth, the last 7 days, and a Murli point.
class JourneyScreen extends StatelessWidget {
  const JourneyScreen({super.key});
  @override
  Widget build(BuildContext context) => NowBuilder(builder: (context, now) {
        final c = context.c, g = _Gold(c), store = context.store, st = store.s, today = dayOf(now), start = store.start, all = store.allDaysWithToday, td = all[today]!;
        final (streak, _) = streaks(all, start, today);
        final point = Content.forDay(today);
        void open(DateTime d) { Native.tick(); openPage(context, DayScreen(d)); }
        final week = [for (var i = 6; i >= 0; i--) plusDays(today, -i)], sums = [for (final d in week) d.isBefore(start) ? null : store.day(d)], top = sums.fold(10, (n, d) => math.max(n, d?.minutes ?? 0));
        return ColoredBox(color: c.canvas, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), child: SafeArea(bottom: false, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 10, 0, 0), child: Row(children: [Expanded(child: T('Journey', ts(30, 38, w6), c.ink)), RoundIcon(Icons.calendar_month_outlined, 'History calendar', () => openPage(context, const HistoryScreen()))])),
          _GoldCard(onTap: () { Native.tick(); openPage(context, const TotalScreen()); }, child: Column(children: [
            Stack(children: [Align(alignment: Alignment.topRight, child: Opacity(opacity: .9, child: CustomPaint(size: const Size.square(92), painter: _Soul(g.gold)))), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Eyebrow('Purusharth Journey', style: _eb, color: g.gold), gapH(4), Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [T('Day ${dayNumber(start, today)}', ts(36, 42, w6), g.text), gapW(8), Flexible(child: T('of your journey', ts(14, 20, w5), g.sub))]),
              T('since ${dMonY(start)}', Ty.label, g.sub.withValues(alpha: .8)), gapH(6), T('See all ›', Ty.labelBold, g.gold)])]), gapH(10),
            Container(height: 1, color: g.gold.withValues(alpha: .22)), gapH(10),
            Row(children: [for (final (i, (v, l)) in [(hm(totalSeconds(st)), 'in remembrance'), ('${totalCount(st)}', 'drills done'), (_days(streak), 'streak')].indexed) ...[if (i > 0) Container(width: 1, height: 38, margin: const EdgeInsets.only(right: 10), color: g.gold.withValues(alpha: .22)),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(v, ts(20, 26, w6), g.text, max: 1), T(l, ts(11.5, 16, w5), g.sub, max: 1)]))]])])),
          SCard(radius: 22, pad: const EdgeInsets.fromLTRB(16, 14, 16, 6), onTap: () => open(today), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [if (!td.rest) ...[_Ring(td.done, td.scheduled, 76, 7), gapW(12)], Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Eyebrow("Today's Purusharth · ${dMon(today)}", style: _eb, color: g.teal), T(_headline(td), ts(22, 28, w6), c.ink), T('${td.minutes} min in remembrance', Ty.label, c.inkMuted)]))]), gapH(6),
            for (final r in td.drills) _DrillRow(r, true, r.minute < minuteOf(now))])),
          SCard(radius: 22, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: Eyebrow('Last 7 days', style: _eb)), T('minutes · tap a bar', ts(12, 16, w5), c.inkMuted)]), gapH(10),
            SizedBox(height: 110, child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 9, children: [for (final (i, d) in week.indexed) Expanded(child: _bar(context, d, sums[i], top, d == today, () => open(d)))])), gapH(6),
            Row(spacing: 9, children: [for (final d in week) Expanded(child: T(d == today ? 'Today' : shortDays[d.weekday - 1], ts(11, 15, w6), d == today ? c.ink : c.inkMuted, align: TextAlign.center, max: 1))])])),
          if (point != null) PointCard(point.text, 'Murli point for today'),
        ]))));
      });

  Widget _bar(BuildContext context, DateTime d, DaySummary? s, int top, bool today, VoidCallback onTap) {
    final c = context.c, m = s?.minutes ?? 0;
    return Semantics(button: s != null, label: tr('${weekdayDMon(d)}, $m minutes${s?.complete == true ? ', complete day' : ''}'), excludeSemantics: true, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: s == null ? null : onTap, child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
      if (s?.complete == true) Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE7C27C))), T(s == null ? '–' : '$m', ts(10.5, 16, w6), today ? c.ink : c.inkMuted, raw: true),
      Container(height: math.max(4, m / top * 70), decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: today ? _barGold : s?.complete == true ? _barDone : [c.surfaceSunk, c.surfaceSunk])))])));
  }
}

const _pad = EdgeInsets.fromLTRB(16, 0, 16, 24);

/// Purusharth done till date, since the install date.
class TotalScreen extends StatelessWidget {
  const TotalScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.c, g = _Gold(c), store = context.store, st = store.s, today = Clock.today(), start = store.start, all = store.allDaysWithToday, n = dayNumber(start, today), sec = totalSeconds(st);
    final (cur, best) = streaks(all, start, today);
    final full = all.values.where((d) => d.complete && !d.date.isBefore(start)).length, weeks = weeklyMinutes(all, start, today), top = weeks.fold(10, (a, w) => math.max(a, w.$2));
    Widget tile(IconData i, String v, String l) => Expanded(child: SCard(radius: 18, pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Icon(i, size: 17, color: g.gold), gapW(6), Expanded(child: T(l, ts(12, 18, w5), c.inkMuted, max: 1))]), T(v, ts(22, 28, w6), c.ink, max: 1)])));
    var month = 0;
    return Page1(pad: _pad, bar: const TopBar('Purusharth Journey', sub: 'Purusharth done till date'), children: [
      _GoldCard(child: Column(children: [CustomPaint(size: const Size.square(64), painter: _Soul(g.gold)), T(_days(n), ts(38, 44, w6), g.text), T('on your journey · since ${dMonY(start)}', ts(13.5, 19, w5), g.sub, align: TextAlign.center)])), gapH(12),
      Row(spacing: 10, children: [tile(Icons.all_inclusive_rounded, hm(sec), 'in remembrance'), tile(Icons.self_improvement_rounded, '${totalCount(st)}', 'drills done')]), gapH(12),
      Row(spacing: 10, children: [tile(Icons.timeline_rounded, '${sec ~/ 60 ~/ math.max(1, n)} min', 'daily average'), tile(Icons.check_circle_rounded, '$full / $n', 'complete days')]), gapH(12),
      Row(spacing: 10, children: [tile(Icons.local_fire_department_rounded, _days(best), 'best streak'), tile(Icons.bolt_rounded, _days(cur), 'current streak')]), gapH(12),
      SCard(radius: 22, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Eyebrow('Minutes per week since install', style: _eb), gapH(10),
        SizedBox(height: 90, child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 8, children: [for (final (i, (_, m)) in weeks.indexed) Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [T('$m', ts(10, 14, w5), c.inkMuted, max: 1, raw: true),
          Container(height: math.max(4, m / top * 66), decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: i == weeks.length - 1 ? _barGold : _barDone)))]))])), gapH(6),
        Row(spacing: 8, children: [for (final (d, _) in weeks) Expanded(child: T(() { final t = d.month != month ? dMon(d) : '${d.day}'; month = d.month; return t; }(), ts(10, 14, w5), c.inkMuted, align: TextAlign.center, max: 1))])])),
    ]);
  }
}

/// The purusharth of one date.
class DayScreen extends StatefulWidget {
  const DayScreen(this.date, {super.key});
  final DateTime date;
  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  late DateTime _d = widget.date;
  @override
  Widget build(BuildContext context) {
    final c = context.c, g = _Gold(c), store = context.store, today = Clock.today(), start = store.start, s = store.day(_d), st = dayStatus(s, today), now = minuteOf(Clock.now());
    final (label, fg) = switch (st) { DayStatus.complete => ('Complete day', g.teal), DayStatus.some => ('Some drills done', c.inkMuted), DayStatus.none => ('No drills done', c.inkMuted), DayStatus.inProgress => ('In progress', g.gold), DayStatus.rest => ('Rest day', c.inkMuted), _ => ('No record', c.inkMuted) };
    Widget nav(IconData i, String l, bool on, int n) => IconButton(tooltip: tr(l), onPressed: on ? () => setState(() => _d = plusDays(_d, n)) : null, icon: Icon(i, color: on ? c.ink : c.inkSubtle));
    return Page1(pad: _pad, bar: TopBar("Today's Purusharth", sub: '${weekdayDMon(_d)} · Day ${dayNumber(start, _d)}', actions: [nav(Icons.keyboard_arrow_left, 'Previous day', _d.isAfter(start), -1), nav(Icons.keyboard_arrow_right, 'Next day', _d.isBefore(today), 1)]), children: s == null ? [
      SCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('No record for this day', Ty.titleMd, c.ink), T('SMRITI began keeping day-by-day history after this date. Your totals still include it.', Ty.body, c.inkMuted)]))
    ] : [
      SCard(radius: 22, pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 18), child: Column(children: [if (!s.rest) _Ring(s.done, s.scheduled, 124, 10), gapH(12),
        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: fg.withValues(alpha: .14), borderRadius: BorderRadius.circular(20)), child: Row(mainAxisSize: MainAxisSize.min, children: [if (st == DayStatus.complete) ...[Icon(Icons.check_circle_rounded, size: 16, color: fg), gapW(5)], T(label, Ty.labelBold, fg)])), gapH(14),
        T('${s.minutes} min', ts(24, 30, w6), c.ink), T('in remembrance', Ty.label, c.inkMuted)])), gapH(12),
      if (s.drills.isNotEmpty) SCard(radius: 22, pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Eyebrow('Drills', style: _eb), for (final r in s.drills) _DrillRow(r, _d == today, _d != today || r.minute < now)])),
    ]);
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static DateTime _month(DateTime d) => DateTime.utc(d.year, d.month);
  late DateTime _m = _month(Clock.today());
  @override
  Widget build(BuildContext context) {
    final c = context.c, g = _Gold(c), store = context.store, today = Clock.today(), start = store.start, end = DateTime.utc(_m.year, _m.month + 1, 0);
    final from = start.isAfter(_m) ? start : _m, to = today.isBefore(end) ? today : end;
    final days = <DateTime, DaySummary>{};
    for (var d = from; !d.isAfter(to); d = plusDays(d, 1)) {
      final s = store.day(d);
      if (s != null) days[d] = s;
    }
    final (_, best) = streaks(days, from, to);
    final full = days.values.where((d) => d.complete).length, sec = days.values.fold(0, (n, d) => n + d.seconds);
    Widget key(String t, {Color? fill, Color? line}) => Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: line == null ? null : Border.all(width: 1.5, color: line))), gapW(5), T(t, ts(11.5, 16, w5), c.inkMuted)]);
    return Page1(pad: _pad, bar: const TopBar('History', sub: 'Tap a day to open its purusharth'), children: [
      SCard(radius: 22, pad: const EdgeInsets.symmetric(horizontal: 10, vertical: 12), child: Column(children: [
        MonthHead(_m, style: ts(21, 28, w6), onPrev: _m.isAfter(_month(start)) ? () => setState(() => _m = DateTime.utc(_m.year, _m.month - 1)) : null, onNext: _m.isBefore(_month(today)) ? () => setState(() => _m = DateTime.utc(_m.year, _m.month + 1)) : null), gapH(4),
        MonthGrid(_m, (d) {
          final s = days[d], out = d.isBefore(start) || d.isAfter(today), x = dayStatus(s, today), done = !out && x == DayStatus.complete, now = d == today;
          final edge = now ? Border.all(width: 2, color: g.gold) : !out && x == DayStatus.some ? Border.all(width: 1.5, color: g.teal) : null;
          return Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Tap(radius: 19, color: done ? g.teal : null, border: edge, onTap: s == null ? null : () => openPage(context, DayScreen(d)), child: SizedBox.square(dimension: 38, child: Center(child: T('${d.day}', ts(13.5, 18, done ? w6 : w5),
              out ? c.inkSubtle.withValues(alpha: .5) : done ? (c.dark ? const Color(0xFF0F3B38) : Colors.white) : s == null ? c.inkSubtle : c.ink, raw: true)))));
        }), gapH(10), Wrap(spacing: 14, children: [key('Complete', fill: g.teal), key('Some drills', line: g.teal), key('Today', line: g.gold)])])), gapH(12),
      SCard(radius: 22, pad: const EdgeInsets.symmetric(horizontal: 6, vertical: 12), child: Row(children: [for (final (i, (v, l)) in [('$full', 'complete days'), ('${sec ~/ 3600} h', 'in remembrance'), (_days(best), 'best streak')].indexed) ...[
        if (i > 0) Container(width: 1, height: 40, color: c.outline.withValues(alpha: .4)), Expanded(child: Column(children: [T(v, ts(22, 28, w6), c.ink), T(l, ts(11.5, 16, w5), c.inkMuted, align: TextAlign.center)]))]])),
    ]);
  }
}
