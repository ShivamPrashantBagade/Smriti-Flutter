import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/content.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/catalogue.dart';
import '../data/logic.dart';
import '../data/media.dart';
import '../data/models.dart';
import '../data/time.dart';
import 'kit.dart';
import 'scene.dart';
import 'theme.dart';

const durationPresets = [1, 3, 5, 7, 10, 15];
const maxCustomMin = 180;

/// A frame of the drill's scene, cropped to the given box.
class DrillThumb extends StatelessWidget {
  const DrillThumb(this.theme, {super.key, this.w, this.h, this.radius = 0});
  final String theme;
  final double? w, h;
  final double radius;
  @override
  Widget build(BuildContext context) => Pic(sceneOf(theme).poster, w: w, h: h, radius: radius, focus: sceneOf(theme).focus);
}

class GlassPill extends StatelessWidget {
  const GlassPill(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: const Color(0x99141010), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 14, color: Colors.white), gapW(4), T(text, ts(12, 18, w6), Colors.white)]));
}

class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(radius: 22, color: context.c.surfaceSunk, label: label, onTap: onTap, child: SizedBox.square(dimension: 44, child: Icon(icon, color: context.c.ink)));
}

/// A small gold tag: NEW, BAPDADA DRILLS · 3 OF 8.
class GoldTag extends StatelessWidget {
  const GoldTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFF6E2B0), borderRadius: BorderRadius.circular(8)),
      child: Eyebrow(text, style: ts(11, 14, w6, 1.1), color: const Color(0xFF5A3D0A)));
}

// ---------- Drills tab ----------

class DrillsScreen extends StatefulWidget {
  const DrillsScreen({super.key, this.tab = 0});
  final int tab;
  @override
  State<DrillsScreen> createState() => _DrillsScreenState();
}

class _DrillsScreenState extends State<DrillsScreen> {
  late int _tab = widget.tab;
  bool _searching = false;
  String _q = '';
  int _length = 0;

  @override
  Widget build(BuildContext context) => NowBuilder(builder: (context, now) {
        final c = context.c, store = context.store, st = store.s, q = _q.trim().toLowerCase();
        final unseen = st.discoverSeen < Content.latestRelease;
        if (_tab == 1 && unseen) WidgetsBinding.instance.addPostFrameCallback((_) => store.markDiscoverSeen());
        return Stack(children: [
          SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 104), child: SafeArea(bottom: false, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            gapH(10),
            Row(children: [Expanded(child: T('Drills', ts(34, 42, w6), c.ink)),
              RoundIcon(_searching ? Icons.close : Icons.search, _searching ? 'Close search' : 'Search drills', () => setState(() { _searching = !_searching; _q = ''; })), gapW(10),
              RoundIcon(Icons.calendar_month_outlined, 'My schedule', () => openPage(context, const MyScheduleScreen()))]),
            if (_searching) Padding(padding: const EdgeInsets.only(top: 12), child: SField(hint: 'Search drills', autofocus: true, max: 40, onChanged: (v) => setState(() => _q = v))),
            gapH(14), Segmented(const ['My drills', 'Discover'], _tab, (i) => setState(() => _tab = i), dotOn: unseen && _tab != 1 ? 1 : -1), gapH(14),
            ...(_tab == 0 ? _mine(context, st, now, q) : _discover(context, st, q)),
          ]))),
          if (_tab == 0) Positioned(right: 20, bottom: 20, child: FloatingActionButton.extended(heroTag: null, elevation: 3, onPressed: () { Native.tick(); openPage(context, const EditDrillScreen(null)); },
              backgroundColor: c.primary, foregroundColor: c.onPrimary, shape: const StadiumBorder(), icon: const Icon(Icons.add), label: T('New drill', Ty.labelLg, c.onPrimary))),
        ]);
      });

  List<Widget> _mine(BuildContext context, AppState st, DateTime now, String q) {
    final c = context.c, next = nextDrill(st, now), all = [for (final d in st.drills) if (q.isEmpty || tr(d.name).toLowerCase().contains(q) || d.name.toLowerCase().contains(q)) d]
      ..sort((a, b) => a.minute != b.minute ? a.minute.compareTo(b.minute) : a.name.compareTo(b.name));
    final on = [for (final d in all) if (d.scheduled) d], not = [for (final d in all) if (!d.scheduled) d];
    Widget head(String t, int n) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 10), child: Row(children: [Expanded(child: T(t, Ty.titleLg, c.ink)), T('$n ${n == 1 ? 'drill' : 'drills'}', Ty.label, c.inkMuted)]));
    Widget group(List<Drill> l) => SCard(radius: 22, pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 2), child: Column(children: [
          for (final (i, d) in l.indexed) ...[if (i > 0) const RowLine(), _MyRow(d, dayOf(now))]]));
    return [
      if (next != null && next.today && q.isEmpty) Tap(radius: 20, color: c.goldContainer, onTap: () => openPage(context, DrillDetailScreen(next.drill.id)), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
        IconDisc(Icons.notifications_active_rounded, c.gold.withValues(alpha: .22), c.goldInk, size: 38), gapW(12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Eyebrow('SCHEDULED TODAY · NEXT', style: ts(11, 14, w6, 1.3), color: c.goldInk),
          T('${next.drill.name} · ${fmtClock(next.when)}', Ty.titleMd, c.onGoldContainer, max: 2)])),
        Icon(Icons.keyboard_arrow_right, color: c.goldInk)]))),
      if (all.isEmpty) _empty(context, st.drills.isEmpty ? 'No drills yet. Tap New drill to make your own, or add one from Discover.' : 'No drills match your search.'),
      if (on.isNotEmpty) ...[head('Scheduled', on.length), group(on)],
      if (not.isNotEmpty) ...[head('Not scheduled', not.length), group(not)],
    ];
  }

  static const _filters = [(0, 999), (0, 2), (3, 5)];
  static const _filterNames = ['All', 'Under 2 min', '3–5 min'];

  List<Widget> _discover(BuildContext context, AppState st, String q) {
    final c = context.c;
    final (lo, hi) = _filters[_length];
    bool keep(CatalogueDrill d) => (_length == 0 || (_length == 1 ? d.minutes < 2 : d.minutes >= lo && d.minutes <= hi)) &&
        (q.isEmpty || d.name.toLowerCase().contains(q) || tr(d.name).toLowerCase().contains(q) || d.hindi.contains(q));
    final shelves = [for (final x in Content.collections) (x, [for (final d in x.drills) if (keep(d)) d])].where((x) => x.$2.isNotEmpty).toList();
    return [
      Wrap(spacing: 8, runSpacing: 8, children: [for (final (i, f) in _filterNames.indexed) SelectChip(f, _length == i, () => setState(() => _length = i))]),
      Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 10), child: Row(children: [Expanded(child: T('Collections', Ty.titleLg, c.ink)), T('${shelves.length}', Ty.label, c.inkMuted, raw: true)])),
      if (shelves.isEmpty) _empty(context, 'No drills match your search.'),
      for (final (i, (x, l)) in shelves.indexed) ...[if (i > 0) gapH(14), _CollectionCard(x, l)],
    ];
  }

  Widget _empty(BuildContext context, String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 0), child: T(t, Ty.body, context.c.inkMuted));
}

class _MyRow extends StatelessWidget {
  const _MyRow(this.d, this.today);
  final Drill d;
  final DateTime today;
  @override
  Widget build(BuildContext context) {
    final c = context.c, chip = tr(scheduleChip(d, today)), time = tr(fmtTime(d.minute)), i = chip.indexOf(time);
    return InkWell(onTap: () { Native.tick(); openPage(context, DrillDetailScreen(d.id)); }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
      Opacity(opacity: d.enabled ? 1 : .5, child: DrillThumb(d.theme, w: 84, h: 84, radius: 16)), gapW(14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        T(d.name, ts(17, 23, w6), c.ink, max: 2), gapH(2),
        if (!d.scheduled) T('${d.duration} min', Ty.label, c.inkMuted)
        else Text.rich(TextSpan(style: Ty.label.copyWith(color: c.inkMuted), children: [
          if (!d.enabled) TextSpan(text: '${tr('Paused')} · '),
          if (i > 0) TextSpan(text: chip.substring(0, i)),
          TextSpan(text: i < 0 ? chip : time, style: TextStyle(fontWeight: w6, color: d.enabled ? c.goldInk : c.inkMuted)),
          if (i >= 0) TextSpan(text: chip.substring(i + time.length)), TextSpan(text: ' · ${tr('${d.duration} min')}')])),
      ])), gapW(10),
      Tap(radius: 21, label: 'Edit drill', border: Border.all(color: c.outline.withValues(alpha: .7)), onTap: () => openPage(context, EditDrillScreen(d.id)), child: SizedBox.square(dimension: 42, child: Icon(Icons.edit_outlined, size: 20, color: c.ink))),
    ])));
  }
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard(this.x, this.shown);
  final Collection x;
  final List<CatalogueDrill> shown;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget chip(String t) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: c.surfaceSunk, borderRadius: BorderRadius.circular(20)), child: T(t, ts(12, 17, w5), c.inkMuted));
    return SCard(radius: 22, pad: EdgeInsets.zero, onTap: () { Native.tick(); openPage(context, CollectionScreen(x)); }, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 150, child: Stack(fit: StackFit.expand, children: [
        if (x.id == 'bapdada') const CustomPaint(painter: _Glow()) else DrillThumb(x.drills.first.scene),
        Positioned(top: 12, left: 12, child: x.isNew ? const GoldTag('NEW') : const SizedBox()),
        Positioned(right: 10, bottom: 10, child: GlassPill(Icons.auto_awesome_motion_outlined, '${x.drills.length} drills')),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow('Collection', style: ts(11, 14, w6, 1.3), color: c.goldInk), gapH(2), T(x.name, ts(22, 28, w6), c.ink),
        if (!I18n.hindi) T(x.hindi, ts(15, 22, w5), c.inkMuted, raw: true), gapH(6), T(x.short, ts(14, 20), c.inkMuted), gapH(12),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final d in shown.take(4)) chip(d.name), if (shown.length > 4) chip('+${shown.length - 4} more')]), gapH(12),
        Row(children: [T('Open', Ty.labelLg, c.primary), gapW(6), Icon(Icons.arrow_forward, size: 18, color: c.primary)]),
      ])),
    ]));
  }
}

/// The Bapdada collection's picture: the point of light with its rings, on a warm glow.
class _Glow extends CustomPainter {
  const _Glow({this.y = .5, this.colors = const [Color(0xFFFFD98A), Color(0xFFE8703A), Color(0xFF7A1F12), Color(0xFF230806)], this.rings = 4});
  final double y;
  final List<Color> colors;
  final int rings;
  @override
  void paint(Canvas k, Size s) {
    final o = Offset(s.width / 2, s.height * y), r = s.longestSide * .72;
    k.drawRect(Offset.zero & s, Paint()..shader = RadialGradient(colors: colors, stops: const [0, .22, .6, 1], center: Alignment(0, y * 2 - 1), radius: r / s.shortestSide).createShader(Offset.zero & s));
    for (var i = 1; i <= rings; i++) {
      k.drawCircle(o, s.shortestSide * .13 * i, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white.withValues(alpha: .34 - i * .06));
    }
    k.drawCircle(o, s.shortestSide * .16, Paint()..shader = RadialGradient(colors: [Colors.white, Colors.white.withValues(alpha: .55), Colors.white.withValues(alpha: 0)], stops: const [0, .25, 1]).createShader(Rect.fromCircle(center: o, radius: s.shortestSide * .16)));
    k.drawCircle(o, 2.5, Paint()..color = Colors.white);
  }
  @override
  bool shouldRepaint(_Glow old) => false;
}

const _looks = {
  'red': [Color(0xFFFFE3B0), Color(0xFFE8703A), Color(0xFF7A1F12), Color(0xFF230806)], 'blue': [Color(0xFFDDEBFF), Color(0xFF6E8FD6), Color(0xFF26365F), Color(0xFF0C1226)],
  'ember': [Color(0xFFFFE9C0), Color(0xFFF09A3E), Color(0xFF8E3B16), Color(0xFF2A0E07)], 'white': [Color(0xFFFFFFFF), Color(0xFFD9D3E8), Color(0xFF6B6486), Color(0xFF221F33)],
  'gold': [Color(0xFFFFF4D8), Color(0xFFE7C27C), Color(0xFF8F6417), Color(0xFF2A1D05)], 'amber': [Color(0xFFFFE7BE), Color(0xFFD98F4E), Color(0xFF6E3517), Color(0xFF1E0D06)],
};

/// The small star-of-light picture of a collection drill (or a frame of its scene).
class DrillStar extends StatelessWidget {
  const DrillStar(this.d, this.size, {super.key});
  final CatalogueDrill d;
  final double size;
  @override
  Widget build(BuildContext context) => _looks[d.look] == null ? DrillThumb(d.scene, w: size, h: size, radius: 14)
      : ClipRRect(borderRadius: BorderRadius.circular(14), child: CustomPaint(size: Size.square(size), painter: _Glow(colors: _looks[d.look]!, rings: 2)));
}

// ---------- a collection ----------

class CollectionScreen extends StatefulWidget {
  const CollectionScreen(this.x, {super.key, this.filter = 0});
  final Collection x;
  final int filter;
  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  late int _max = widget.filter;
  @override
  Widget build(BuildContext context) {
    final c = context.c, st = context.store.s, x = widget.x, today = Clock.today(), l = [for (final d in x.drills) if (_max == 0 || d.minutes < _max) d];
    int under(int m) => x.drills.where((d) => d.minutes < m).length;
    Widget tile(String t) => Expanded(child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.hairline)), child: T(t, ts(16, 22, w6), c.ink, align: TextAlign.center)));
    return Bars(lightIcons: true, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 300, child: Stack(fit: StackFit.expand, children: [
        if (x.id == 'bapdada') const CustomPaint(painter: _Glow(y: .46)) else DrillThumb(x.drills.first.scene),
        Align(alignment: Alignment.topLeft, child: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _GlassCircle(Icons.arrow_back, 'Back', () => Navigator.pop(context))))),
        Positioned(right: 16, bottom: 40, child: GlassPill(Icons.schedule, '${x.minutes} min')),
      ])),
      Transform.translate(offset: const Offset(0, -24), child: Container(padding: EdgeInsets.fromLTRB(20, 22, 20, 12 + MediaQuery.paddingOf(context).bottom), decoration: BoxDecoration(color: c.canvas, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(alignment: Alignment.centerLeft, child: GoldTag('Collection · ${x.drills.length} drills')), gapH(10), T(x.name, ts(32, 40, w6), c.ink), if (!I18n.hindi) T(x.hindi, ts(18, 26, w5), c.inkMuted, raw: true),
        gapH(8), T(x.about, Ty.body, c.inkMuted), gapH(16), Row(spacing: 10, children: [tile('${x.drills.length} drills'), tile('${x.minutes} min in all')]), gapH(20),
        const Eyebrow('Filter by time'), gapH(10),
        Wrap(spacing: 8, runSpacing: 8, children: [SelectChip('All', _max == 0, () => setState(() => _max = 0), count: x.drills.length),
          for (final m in [3, 5]) SelectChip('Under $m min', _max == m, () => setState(() => _max = m), count: under(m))]), gapH(14),
        if (_max > 0) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [Expanded(child: T('${l.length} of ${x.drills.length} drills · ${l.fold(0, (n, d) => n + d.minutes)} min', Ty.label, c.inkMuted)),
          GestureDetector(onTap: () => setState(() => _max = 0), child: T('Clear', Ty.labelBold, c.primary))])),
        SCard(radius: 22, pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 2), child: Column(children: [for (final (i, d) in l.indexed) ...[if (i > 0) const RowLine(), _row(context, st, d, today)]])),
        if (x.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: T(x.note, Ty.label, c.inkSubtle, align: TextAlign.center)),
      ]))),
    ])));
  }

  Widget _row(BuildContext context, AppState st, CatalogueDrill d, DateTime today) {
    final c = context.c, x = widget.x, mine = x.mine(st, d), added = mine.isNotEmpty, times = [for (final m in mine) if (m.scheduled) tr(fmtTime(m.minute))].join(', ');
    return InkWell(onTap: () { Native.tick(); openPage(context, DiscoverDetailScreen(x, d)); }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
      SizedBox(width: 20, child: T('${x.drills.indexOf(d) + 1}', Ty.labelBold, c.inkSubtle, raw: true, align: TextAlign.center)), gapW(10), DrillStar(d, 56), gapW(12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(d.name, ts(16, 22, w6), c.ink, max: 2), if (!I18n.hindi) T(d.hindi, Ty.label, c.inkMuted, raw: true, max: 1),
        T(added ? '${tr('${d.minutes} min')} · ${times.isEmpty ? tr('no time yet') : times}' : tr('${d.minutes} min'), Ty.label, added ? c.goldInk : c.inkMuted, raw: true)])), gapW(8),
      Tap(radius: 21, label: added ? 'In My drills' : 'Add to My drills', color: added ? c.primaryContainer : null, border: added ? null : Border.all(color: c.outline),
          onTap: () => added ? openPage(context, DrillDetailScreen(mine.first.id)) : showScheduleSheet(context, d.toDrill('pending-${d.id}'), adding: d),
          child: SizedBox.square(dimension: 42, child: Icon(added ? Icons.check_rounded : Icons.add, size: 22, color: added ? c.onPrimaryContainer : c.ink))),
    ])));
  }
}

// ---------- detail ----------

class _GlassCircle extends StatelessWidget {
  const _GlassCircle(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(radius: 21, color: const Color(0x66141010), label: label, onTap: onTap, child: SizedBox.square(dimension: 42, child: Icon(icon, size: 22, color: Colors.white)));
}

/// The scene fills the top (a still frame, or 15 s of the drill without sound after Preview), then the details on a sheet
/// that overlaps it, and two buttons at the foot.
class _Detail extends StatefulWidget {
  const _Detail({required this.scene, required this.minutes, this.topEnd, required this.buttons, required this.children});
  final Scene scene;
  final int minutes;
  final Widget? topEnd;
  final List<Widget> buttons, children;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  Timer? _t;
  int _left = 15;
  void _toggle() {
    _t?.cancel();
    setState(() { _playing = !_playing; _left = 15; });
    if (_playing) _t = Timer.periodic(const Duration(seconds: 1), (t) => setState(() { if (--_left <= 0) { t.cancel(); _playing = false; _left = 15; } }));
  }
  bool _playing = false;
  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c, bottom = MediaQuery.paddingOf(context).bottom;
    return Bars(lightIcons: true, child: Column(children: [
      Expanded(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: MediaQuery.sizeOf(context).height * .56, child: Stack(fit: StackFit.expand, children: [
          Pic(widget.scene.poster, focus: widget.scene.focus), if (_playing) LiveScene(widget.scene),
          Align(alignment: Alignment.topCenter, child: SafeArea(bottom: false, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Row(children: [_GlassCircle(Icons.arrow_back, 'Back', () => Navigator.pop(context)), const Spacer(), ?widget.topEnd])))),
          Positioned(left: 16, right: 16, bottom: 40, child: Row(children: [
            Tap(radius: 20, color: const Color(0xF2FFFBF4), onTap: _toggle, child: Padding(padding: const EdgeInsets.fromLTRB(8, 6, 14, 6), child: Row(children: [
              IconDisc(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded, c.primary, c.onPrimary, size: 24, icons: 16), gapW(8), T('Preview · 0:${_left.toString().padLeft(2, '0')}', Ty.labelBold, const Color(0xFF2E2620))]))),
            const Spacer(), GlassPill(Icons.schedule, '${widget.minutes} min')])),
        ])),
        Transform.translate(offset: const Offset(0, -24), child: Container(padding: const EdgeInsets.fromLTRB(22, 22, 22, 0), decoration: BoxDecoration(color: c.canvas, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: widget.children))),
      ]))),
      Padding(padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottom), child: Row(spacing: 12, children: widget.buttons)),
    ]));
  }
}

class DrillDetailScreen extends StatelessWidget {
  const DrillDetailScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final c = context.c, d = context.store.s.drill(id);
    if (d == null) return Page1(bar: const TopBar(''), children: [T('This drill is no longer in My drills.', Ty.body, c.inkMuted)]);
    final paused = d.scheduled && !d.enabled;
    void edit() => showScheduleSheet(context, d);
    return _Detail(scene: sceneOf(d.theme), minutes: d.duration, topEnd: _GlassCircle(Icons.edit_outlined, 'Edit drill', () => openPage(context, EditDrillScreen(d.id))), buttons: [
      Expanded(child: SButton('Start drill', () => beginDrill(context, d.id), icon: Icons.play_arrow_rounded, large: true, fill: true)),
      Expanded(child: SButton('Schedule', edit, kind: Btn.outlined, large: true, fill: true)),
    ], children: [
      T(d.name, ts(32, 40, w6), c.ink), gapH(4), T('${d.duration} min · ${d.line.isNotEmpty ? d.line : sceneOf(d.theme).description}', Ty.body, c.inkMuted),
      gapH(18),
      _DetailRow(paused ? Icons.notifications_paused_rounded : d.scheduled ? Icons.notifications_active_rounded : Icons.schedule, 'Time',
          d.scheduled ? '${paused ? 'Paused · ' : ''}${scheduleChip(d, Clock.today())}' : 'No time yet', d.scheduled ? 'Edit' : 'Set time', edit, gold: d.scheduled && !paused),
      gapH(10),
      _DetailRow(Icons.timer_outlined, 'Duration', '${d.duration} min', 'Edit', () => sheet(context, (_) => _DurationSheet(d.id), side: 20)),
      gapH(24),
    ]);
  }
}

/// One thing about the drill that can be changed right here: its name, its value and Edit.
class _DetailRow extends StatelessWidget {
  const _DetailRow(this.icon, this.label, this.value, this.action, this.onTap, {this.gold = false});
  final IconData icon;
  final String label, value, action;
  final VoidCallback onTap;
  final bool gold;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(radius: 18, color: gold ? c.goldContainer : c.surfaceSunk, onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11), child: Row(children: [
      Icon(icon, size: 22, color: gold ? c.goldInk : c.inkMuted), gapW(12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(label, Ty.label, gold ? c.onGoldContainer.withValues(alpha: .8) : c.inkMuted), T(value, ts(16, 23, w6), gold ? c.onGoldContainer : c.ink)])),
      gapW(8), Icon(Icons.edit_outlined, size: 16, color: gold ? c.goldInk : c.primary), gapW(5), T(action, Ty.labelBold, gold ? c.goldInk : c.primary)])));
  }
}

/// How long the drill runs.
class _DurationSheet extends StatelessWidget {
  const _DurationSheet(this.id);
  final String id;
  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.readStore, d = context.store.s.drill(id);
    if (d == null) return const SizedBox();
    void set(int v) { store.saveDrill(store.s.drill(id)!.copyWith(duration: v)); Navigator.pop(context); }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [DrillThumb(d.theme, w: 76, h: 46, radius: 10), gapW(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('Duration', ts(24, 30, w6), c.ink), T(d.name, Ty.label, c.inkMuted, max: 1)])),
        IconButton(onPressed: () => Navigator.pop(context), tooltip: tr('Close'), icon: Icon(Icons.close, color: c.ink))]),
      gapH(16),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final v in durationPresets) SelectChip('$v min', d.duration == v, () => set(v)),
        SelectChip(durationPresets.contains(d.duration) ? '+ Custom' : 'Custom · ${d.duration} min', !durationPresets.contains(d.duration),
            () => showDialog(context: context, builder: (_) => _CustomMinutes(d.duration, (v) => WidgetsBinding.instance.addPostFrameCallback((_) { if (context.mounted) set(v); }))))]),
      gapH(14), T('The video and music loop for the whole time.', Ty.label, c.inkSubtle),
    ]);
  }
}

/// A drill inside a collection: what you'll do, then Try now and Add to My drills.
class DiscoverDetailScreen extends StatelessWidget {
  const DiscoverDetailScreen(this.x, this.d, {super.key});
  final Collection x;
  final CatalogueDrill d;
  @override
  Widget build(BuildContext context) {
    final c = context.c, st = context.store.s, mine = x.mine(st, d).firstOrNull;
    return _Detail(scene: sceneOf(d.scene), minutes: d.minutes, buttons: mine == null ? [
      Expanded(flex: 2, child: SButton('Try now', () => tryDrill(context, d.id), kind: Btn.outlined, large: true, fill: true)),
      Expanded(flex: 3, child: SButton('Add to My drills', () => showScheduleSheet(context, d.toDrill('pending-${d.id}'), adding: d), large: true, fill: true)),
    ] : [
      Expanded(flex: 10, child: SButton('Start drill', () => beginDrill(context, mine.id), icon: Icons.play_arrow_rounded, large: true, fill: true)),
      Expanded(flex: 13, child: SButton('Open in My drills', () => openPage(context, DrillDetailScreen(mine.id)), kind: Btn.outlined, large: true, fill: true)),
    ], children: [
      GoldTag('${tr(x.name)} · ${x.drills.indexOf(d) + 1} of ${x.drills.length}'), gapH(10), T(d.name, ts(32, 40, w6), c.ink), if (!I18n.hindi) T(d.hindi, ts(18, 26, w5), c.inkMuted, raw: true), gapH(4),
      T('${d.minutes} min · ${d.line}', Ty.body, c.inkMuted),
      if (mine != null) ...[gapH(18), Tap(radius: 18, color: c.primaryContainer, onTap: () => showScheduleSheet(context, mine), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(children: [
        Icon(Icons.check_circle_rounded, size: 22, color: c.onPrimaryContainer), gapW(12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('In My drills', ts(15, 22, w6), c.onPrimaryContainer),
          T(mine.scheduled ? '${mine.enabled ? '' : 'Paused · '}${scheduleChip(mine, Clock.today())}' : 'No time yet — tap to choose one', Ty.label, c.onPrimaryContainer)])), T(mine.scheduled ? 'Edit' : 'Set time', Ty.labelBold, c.onPrimaryContainer)])))],
      if (d.steps.isNotEmpty) ...[
        gapH(22), const Eyebrow("What you'll do"), gapH(10),
        for (final (i, s) in d.steps.indexed) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 26, height: 26, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.goldContainer), child: T('${i + 1}', ts(13, 16, w6), c.goldInk, raw: true)), gapW(12), Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: T(s, Ty.body, c.ink)))])),
        gapH(4), T('Sample wording. The Murli date will be added here.', Ty.label, c.inkSubtle)],
      gapH(24),
    ]);
  }
}

// ---------- schedule sheet ----------

/// Schedule a drill: time (the clock dial and quick picks) and repeat (Once, Daily, or chosen weekdays).
void showScheduleSheet(BuildContext context, Drill d, {CatalogueDrill? adding}) => sheet(context, (_) => _ScheduleSheet(d, adding, context), side: 20);

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet(this.d, this.adding, this.page);
  final Drill d;
  final CatalogueDrill? adding;
  final BuildContext page;
  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  static const _quick = [210, 390, 780, 1140];
  late int _minute = widget.d.minute;
  late int _repeat = !widget.d.scheduled ? 1 : widget.d.once != null ? 0 : widget.d.days == allDays ? 1 : 2;
  late int _days = widget.d.scheduled ? widget.d.days : allDays;

  void _done(String msg, {String? open}) {
    Navigator.pop(context);
    if (widget.page.mounted) toast(widget.page, tr(msg), action: open == null ? null : 'View', onAction: () => openPage(widget.page, DrillDetailScreen(open!)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, d = widget.d, store = context.readStore, adding = widget.adding;
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 8), child: Eyebrow(t, style: ts(11, 14, w6, 1.3), color: c.inkSubtle));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [DrillThumb(d.theme, w: 76, h: 46, radius: 10), gapW(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('Schedule drill', ts(24, 30, w6), c.ink), T('${d.name} · ${d.duration} min', Ty.label, c.inkMuted, max: 1)])),
        IconButton(onPressed: () => Navigator.pop(context), tooltip: tr('Close'), icon: Icon(Icons.close, color: c.ink))]),
      if (adding != null) Padding(padding: const EdgeInsets.only(top: 12), child: T('When should it come to you? You can change this any time.', Ty.body, c.inkMuted)),
      gapH(16), PickerField(fmtTime(_minute), () async { final m = await pickTime(context, _minute); if (m != null) setState(() => _minute = m); }, icon: Icons.schedule), gapH(12),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 8, children: [for (final m in _quick) SelectChip(fmtTime(m), _minute == m, () => setState(() => _minute = m))])),
      label('REPEAT'),
      Segmented(const ['Once', 'Daily', 'Weekdays'], _repeat, (i) => setState(() { _repeat = i; if (i == 2 && (_days == allDays || _days == 0)) _days = 31; if (i == 1) _days = allDays; }), height: 44), gapH(12),
      if (_repeat == 0) T('Rings once, ${dayWord(onceDate(_minute, Clock.now()), Clock.today())} at ${fmtTime(_minute)}.', Ty.label, c.inkMuted)
      else DayCircles(_repeat == 1 ? allDays : _days, (i) { final n = (_repeat == 1 ? allDays : _days) ^ (1 << i); if (n != 0) setState(() { _days = n; _repeat = n == allDays ? 1 : 2; }); }),
      gapH(18),
      SButton('Save', () {
        final once = _repeat == 0 ? onceDate(_minute, Clock.now()) : null, days = _repeat == 1 ? allDays : _days, today = Clock.today();
        final id = adding != null ? store.addFromCatalogue(adding) : d.id;
        store.setSchedule(id, _minute, days, once);
        _done(adding != null ? '${d.name} added · ${scheduleChip(d.copyWith(minute: _minute, days: days, once: once, clearOnce: once == null, scheduled: true), today)}' : savedText(d.name, _minute, days, once, today), open: adding != null ? id : null);
      }, large: true),
      if (d.scheduled && adding == null) TextButton(onPressed: () { store.unschedule(d.id); _done('${d.name} removed from your schedule'); }, child: T('Remove from schedule', Ty.labelBold, c.error)),
    ]);
  }
}

// ---------- my schedule ----------

class MyScheduleScreen extends StatelessWidget {
  const MyScheduleScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.store, st = store.s, now = Clock.now(), next = nextDrill(st, now);
    final l = [for (final d in st.drills) if (d.scheduled) d]..sort((a, b) => a.minute.compareTo(b.minute));
    void pick() => sheet(context, (x) => _PickDrill(context), side: 20);
    final bar = TopBar('My schedule', size: 22, actions: [IconButton(onPressed: pick, tooltip: tr('Schedule a drill'), icon: Icon(Icons.add, color: c.ink))]);
    if (l.isEmpty) {
      return Column(children: [bar, Expanded(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconDisc(Icons.notifications_active_rounded, c.goldContainer, c.goldInk, size: 72, icons: 34), gapH(18), T('Nothing scheduled yet', ts(24, 32, w6), c.ink), gapH(6),
        T('Pick a drill and a time. At that time it opens by itself, with a soft chime.', Ty.body, c.inkMuted, align: TextAlign.center), gapH(22), SButton('Schedule your first drill', pick, large: true)])))]);
    }
    final eb = next == null ? '' : next.today ? ' · next at ${fmtClock(next.when)}' : ' · next ${nextEyebrow(next, now).replaceAll(' · ', ' at ').replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toLowerCase())}';
    final groups = [('MORNING', 0, 720), ('AFTERNOON', 720, 1020), ('EVENING', 1020, 1440)];
    return Page1(bar: bar, children: [
      Padding(padding: const EdgeInsets.only(left: 4, bottom: 4), child: T('${l.length} ${l.length == 1 ? 'drill' : 'drills'} scheduled$eb', Ty.body, c.inkMuted)),
      for (final (name, a, b) in groups) if (l.any((d) => d.minute >= a && d.minute < b)) ...[
        Padding(padding: const EdgeInsets.fromLTRB(4, 18, 0, 8), child: Eyebrow(name, style: ts(11, 14, w6, 1.3), color: c.inkSubtle)),
        SCard(pad: EdgeInsets.zero, child: Column(children: [for (final (i, d) in [for (final d in l) if (d.minute >= a && d.minute < b) d].indexed) ...[if (i > 0) const RowLine(), _row(context, store, d)]]))],
      Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 24), child: Row(children: [Icon(Icons.info_outline, size: 16, color: c.inkSubtle), gapW(8), Expanded(child: T('Swipe a row to delete. Paused drills keep their time.', Ty.label, c.inkSubtle))])),
    ]);
  }

  Widget _row(BuildContext context, Store store, Drill d) {
    final c = context.c, t = fmtTime(d.minute).split(' ');
    Widget bin(Alignment a) => Container(color: c.errorContainer, alignment: a, padding: const EdgeInsets.symmetric(horizontal: 22), child: Icon(Icons.delete_outline, color: c.onErrorContainer));
    return Dismissible(key: ValueKey(d.id), background: bin(Alignment.centerLeft), secondaryBackground: bin(Alignment.centerRight),
        onDismissed: (_) { store.unschedule(d.id); toast(context, tr('${d.name} removed from your schedule')); },
        child: InkWell(onTap: () => showScheduleSheet(context, d), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
          Expanded(child: Opacity(opacity: d.enabled ? 1 : .5, child: Row(children: [DrillThumb(d.theme, w: 64, h: 44, radius: 10), gapW(14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(text: t[0], children: [TextSpan(text: '  ${t[1]}', style: ts(13, 18, w5))]), style: ts(24, 30, w6).copyWith(color: c.ink)), T('${d.name} · ${repeatText(d, Clock.today())}', Ty.label, c.inkMuted, max: 1)]))]))),
          gapW(8), SSwitch(d.enabled, (on) => store.setEnabled(d.id, on))]))));
  }
}

class _PickDrill extends StatelessWidget {
  const _PickDrill(this.page);
  final BuildContext page;
  @override
  Widget build(BuildContext context) {
    final c = context.c, l = [...context.readStore.s.drills]..sort((a, b) => a.scheduled != b.scheduled ? (a.scheduled ? 1 : -1) : a.name.compareTo(b.name));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T('Schedule a drill', ts(24, 30, w6), c.ink), T('Choose from My drills', Ty.label, c.inkMuted), gapH(10),
      for (final d in l) InkWell(borderRadius: BorderRadius.circular(14), onTap: () { Navigator.pop(context); showScheduleSheet(page, d); }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
        DrillThumb(d.theme, w: 64, h: 40, radius: 9), gapW(12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(d.name, ts(15, 22, w6), c.ink, max: 1), T('${d.duration} min · ${d.scheduled ? scheduleChip(d, Clock.today()) : 'not scheduled'}', Ty.label, c.inkMuted)]))]))),
      gapH(8), const RowLine(),
      InkWell(onTap: () { Navigator.pop(context); openPage(page, const EditDrillScreen(null)); }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(children: [Icon(Icons.add_circle_outline, color: c.primary), gapW(12), T('Create a custom drill', ts(15, 22, w6), c.primary)]))),
    ]);
  }
}

// ---------- new / edit drill ----------

class SField extends StatelessWidget {
  const SField({super.key, this.controller, this.hint, this.onChanged, this.max = 60, this.autofocus = false, this.error = false, this.lines = 1});
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final int max, lines;
  final bool autofocus, error;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    OutlineInputBorder b(Color x) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: x));
    return TextField(controller: controller, onChanged: onChanged, autofocus: autofocus, minLines: lines, maxLines: lines == 1 ? 1 : lines + 2, inputFormatters: [LengthLimitingTextInputFormatter(max)], textCapitalization: TextCapitalization.sentences,
        style: Ty.bodyLg.copyWith(color: c.ink), cursorColor: c.primary, decoration: InputDecoration(hintText: hint == null ? null : tr(hint!), hintStyle: Ty.bodyLg.copyWith(color: c.inkSubtle), filled: true, fillColor: c.surfaceSunk,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), enabledBorder: b(error ? c.error : c.outline.withValues(alpha: .6)), focusedBorder: b(error ? c.error : c.primary)));
  }
}

/// New or edit drill: name, video, music, time, duration and repeat, nothing else.
class EditDrillScreen extends StatefulWidget {
  const EditDrillScreen(this.id, {super.key});
  final String? id;
  @override
  State<EditDrillScreen> createState() => _EditDrillScreenState();
}

class _EditDrillScreenState extends State<EditDrillScreen> with WidgetsBindingObserver {
  late final Store _store = context.readStore;
  late final Drill? _old = widget.id == null ? null : _store.s.drill(widget.id);
  late final _name = TextEditingController(text: _old?.name ?? '');
  late int _minute = _old?.minute ?? (Clock.now().hour + 1) % 24 * 60, _duration = _old?.duration ?? _store.s.prefs.defaultDuration, _days = _old?.days ?? allDays;
  late String _scene = sceneOf(_old?.theme ?? scenes.first.key).key, _music = _old == null ? musicTracks[1].key : musicOf(_old.music).key;
  // A drill that has no time yet gets one only when it is chosen here.
  late bool _timed = _old?.scheduled ?? true, _once = _old != null && _old.scheduled && _old.once != null;
  bool _touched = false;
  String? _playing;
  late final void Function() _off = Native.on('audioEnded', (k) { if (k == 'preview' && mounted) setState(() => _playing = null); });

  @override
  void initState() {
    super.initState();
    _off;
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _stop();
  }
  void _stop() {
    Native.call('previewStop');
    if (mounted && _playing != null) setState(() => _playing = null);
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _off();
    Native.call('previewStop');
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final cat = _scene == 'sakash' ? Category.SAKAASH : _old != null && _old.category != Category.SAKAASH ? _old.category : Category.MEDITATION, name = _name.text.trim();
    // Editing keeps everything else the drill already had; a paused drill stays paused.
    final once = _once ? onceDate(_minute, Clock.now()) : null, edited = _old?.copyWith(name: name, duration: _duration, category: cat, theme: _scene, music: _music);
    _store.saveDrill((_timed ? edited?.copyWith(minute: _minute, days: _days == 0 ? allDays : _days, once: once, clearOnce: once == null, fullScreen: true, scheduled: true,
        enabled: _old!.scheduled ? _old.enabled : true) : edited) ??
        Drill(id: newId(), name: name, minute: _minute, duration: _duration, category: cat, theme: _scene, music: _music, days: _days == 0 ? allDays : _days));
    Navigator.pop(context);
  }

  String get _first {
    final t = nextTime(Drill(id: '', name: '', minute: _minute, duration: 1, theme: '', days: _days == 0 ? allDays : _days), Clock.now());
    if (t == null) return '';
    final n = daysBetween(Clock.today(), dayOf(t));
    return 'First reminder ${n == 0 ? 'today' : n == 1 ? 'tomorrow' : shortDays[t.weekday - 1]} at ${fmtTime(_minute)}';
  }

  String get _completeAt {
    final sec = (_duration * 60 * completeFraction).toInt(), m = sec ~/ 60, s = sec % 60;
    return m == 0 ? 'after $s sec' : s == 0 ? 'after $m min' : 'after $m min $s sec';
  }

  void _custom() => showDialog(context: context, builder: (_) => _CustomMinutes(_duration, (v) => setState(() => _duration = v)));

  void _delete() => dialog(context, title: 'Delete this drill?', body: (x) => T('The remembrance it already gave stays in your journey.', Ty.body, x.c.inkMuted), actions: (x) => [
        SButton('Keep it', () => Navigator.pop(x), kind: Btn.outlined, compact: true),
        textButton(x, 'Delete drill', () { _store.deleteDrill(widget.id!); Navigator.pop(x); Navigator.of(context).popUntil((r) => r.isFirst); }, color: x.c.error)]);

  @override
  Widget build(BuildContext context) {
    final c = context.c, valid = _name.text.trim().isNotEmpty;
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 22, bottom: 8), child: T(t, ts(15, 24, w6), c.ink));
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: w);
    return Page1(pad: EdgeInsets.zero, bar: TopBar(_old == null ? 'New drill' : 'Edit drill', close: true, actions: [if (_old != null) textButton(context, 'Delete', _delete, color: c.error)]),
        footer: Column(children: [SizedBox(width: double.infinity, child: SButton('Save drill', _save, large: true, enabled: valid)), gapH(8),
          T(!valid ? 'Add a name to save this drill.' : _old == null ? _first : 'Changes apply from the next drill', Ty.label, c.inkSubtle, align: TextAlign.center)]),
        children: [
      pad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        label('Drill name'), Focus(onFocusChange: (f) { if (!f && !_touched) setState(() => _touched = true); }, child: SField(controller: _name, hint: 'e.g. Afternoon Swaroop', error: _touched && !valid, onChanged: (_) => setState(() {}))),
        if (_touched && !valid) Padding(padding: const EdgeInsets.only(top: 4), child: T('Give this drill a name.', Ty.label, c.error)),
        label('Select video when the drill begins'), T('Plays full screen on a loop for the whole drill.', Ty.label, c.inkMuted), gapH(14), Eyebrow('MEDITATION VIDEOS', style: ts(11, 14, w6, 1.3), color: c.inkSubtle), gapH(8)])),
      SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [for (final s in scenes) _tile(context, s)])),
      pad(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        label('Music'), T('Loops for the whole drill in Home mode. In Office mode the drill plays without sound.', Ty.label, c.inkMuted), gapH(10),
        SCard(pad: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Column(children: [for (final t in musicTracks) _track(context, t)])),
        label('Time'), PickerField(_timed ? fmtTime(_minute) : 'No time yet — tap to choose one', () async { final m = await pickTime(context, _minute); if (m != null && mounted) setState(() { _minute = m; _timed = true; }); }, icon: Icons.schedule),
        label('Duration'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final d in durationPresets) SelectChip('$d min', _duration == d, () => setState(() => _duration = d)),
          SelectChip(durationPresets.contains(_duration) ? '+ Custom' : 'Custom · $_duration min', !durationPresets.contains(_duration), _custom)]), gapH(6),
        T('Marked complete at 80% · $_completeAt', Ty.label, c.inkSubtle),
        if (_timed) ...[label('Repeat'), DayCircles(_once ? 0 : _days, (i) => setState(() { _days = _once ? 1 << i : _days ^ 1 << i; _once = false; }), size: 42), gapH(6),
          T(_once ? 'Rings once, ${dayWord(onceDate(_minute, Clock.now()), Clock.today())} at ${fmtTime(_minute)}.' : daysSummary(_days), Ty.label, c.inkMuted)],
        gapH(24),
      ])),
    ]);
  }

  Widget _tile(BuildContext context, Scene s) {
    final c = context.c, on = _scene == s.key;
    return Semantics(label: tr(s.label), selected: on, button: true, child: GestureDetector(onTap: () { Native.tick(); setState(() => _scene = s.key); }, child: SizedBox(width: 104, child: Column(children: [
      Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), border: Border.all(width: 2, color: on ? c.primary : Colors.transparent)),
          child: Stack(children: [Pic(s.poster, w: 94, h: 140, radius: 13), if (on) Positioned(right: 6, top: 6, child: IconDisc(Icons.check, c.primary, c.onPrimary, size: 22, icons: 14))])),
      gapH(4), T(s.label, ts(12, 16, on ? w6 : w5), on ? c.ink : c.inkMuted, align: TextAlign.center, max: 2)]))));
  }

  Widget _track(BuildContext context, MusicTrack t) {
    final c = context.c, sel = _music == t.key, on = _playing == t.key;
    return Tap(radius: 14, color: sel ? c.primaryContainer.withValues(alpha: c.dark ? .35 : .4) : null, onTap: () => setState(() => _music = t.key), child: Padding(padding: const EdgeInsets.all(4), child: Row(children: [
      Padding(padding: const EdgeInsets.all(12), child: RadioDot(sel)), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(t.label, ts(15, 22, sel ? w6 : FontWeight.w400), c.ink), T(on ? 'Playing preview · ${t.description}' : t.description, Ty.label, on ? c.primary : c.inkMuted)])),
      if (!t.silent) IconButton(tooltip: tr(on ? 'Stop preview' : 'Preview'), onPressed: () { Native.tick(); if (on) return _stop(); Native.call('previewPlay', t.key); setState(() => _playing = t.key); },
          icon: IconDisc(on ? Icons.stop_rounded : Icons.play_arrow_rounded, on ? c.primary : c.surfaceSunk, on ? c.onPrimary : c.ink, size: 36, icons: 18))])));
  }
}

class _CustomMinutes extends StatefulWidget {
  const _CustomMinutes(this.initial, this.onPick);
  final int initial;
  final ValueChanged<int> onPick;
  @override
  State<_CustomMinutes> createState() => _CustomMinutesState();
}

class _CustomMinutesState extends State<_CustomMinutes> {
  late final _t = TextEditingController(text: '${widget.initial}');
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c, v = int.tryParse(_t.text), ok = v != null && v >= 1 && v <= maxCustomMin;
    Widget step(IconData i, int d) => Tap(radius: 20, border: Border.all(color: c.outline), onTap: () => setState(() => _t.text = '${((v ?? 1) + d).clamp(1, maxCustomMin)}'), child: SizedBox.square(dimension: 40, child: Icon(i, color: c.ink)));
    return AlertDialog(title: T('Custom duration', Ty.titleLg, c.ink), content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [step(Icons.remove, -1), gapW(12), Expanded(child: TextField(controller: _t, textAlign: TextAlign.center, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)], onChanged: (_) => setState(() {}), style: Ty.titleLg.copyWith(color: c.ink), decoration: InputDecoration(suffixText: tr('min')))), gapW(12), step(Icons.add, 1)]), gapH(10),
      T(ok ? 'The video and music loop for the whole time.' : 'Choose 1 to $maxCustomMin minutes.', Ty.label, ok ? c.inkMuted : c.error)]),
      actions: [textButton(context, 'Cancel', () => Navigator.pop(context)), TextButton(onPressed: ok ? () { widget.onPick(v); Navigator.pop(context); } : null, child: T('Set', Ty.labelLg, ok ? c.primary : c.inkSubtle))]);
  }
}
