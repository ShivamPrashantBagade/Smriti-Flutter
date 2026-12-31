import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/history.dart';
import '../data/logic.dart';
import '../data/models.dart';
import '../data/time.dart';
import 'drills.dart';
import 'effects.dart';
import 'kit.dart';
import 'theme.dart';

const playLink = 'https://play.google.com/store/apps/details?id=app.smriti';
const _looks = ['Golden', 'Night sky', 'Lotus light'];

/// A drill done more than once today is one row: "×2", minutes added up.
class DoneRow {
  const DoneRow(this.name, this.times, this.minutes);
  final String name;
  final int times, minutes;
}

class ShareData {
  const ShareData(this.rows, this.minutes, this.streak, this.date, this.name);
  final List<DoneRow> rows;
  final int minutes, streak;
  final String date, name;
}

class ShareShow {
  const ShareShow({this.list = true, this.minutes = true, this.streak = true, this.name = false});
  final bool list, minutes, streak, name;
}

ShareData shareData(Store store, DateTime now) {
  final st = store.s, today = dayOf(now), todays = [for (final c in st.completions) if (c.date == today) c], groups = <String, List<Drill>>{};
  for (final i in todayItems(st, now)) {
    if (i.status == RowStatus.done) (groups[i.drill.name] ??= []).add(i.drill);
  }
  int mins(int sec, int least) => math.max(least, (sec + 30) ~/ 60);
  return ShareData([for (final e in groups.entries) DoneRow(e.key, e.value.length, mins(todays.where((c) => e.value.any((d) => d.id == c.drillId)).fold(0, (n, c) => n + c.seconds), e.value.length))],
      mins(todays.fold(0, (n, c) => n + c.seconds), 1), streaks(store.allDaysWithToday, store.start, today).$1, dMonY(today), st.prefs.shareName);
}

// ---------- the picture: 360 wide, 450 tall for chats and 640 for Status and Stories, exported at 1080 px ----------

bool _indic(String s) => s.runes.any((r) => r >= 0x0900 && r <= 0x0DFF);
TextStyle _mk(double size, double line, FontWeight w, [double spacing = 0]) => ts(size, line, w, spacing);
TextStyle _tiro(double size, double line, {bool italic = false}) => ts(size, line).copyWith(fontFamily: 'Tiro', fontStyle: italic ? FontStyle.italic : FontStyle.normal);

class ShareImage extends StatelessWidget {
  const ShareImage(this.look, this.d, this.show, {super.key, this.story = false});
  final int look;
  final ShareData d;
  final ShareShow show;
  final bool story;

  @override
  Widget build(BuildContext context) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling), child: SizedBox(width: 360, height: story ? 640 : 450, child: CustomPaint(painter: _Back(look, story), child: Padding(
      padding: story ? const EdgeInsets.fromLTRB(18, 26, 18, 16) : const EdgeInsets.fromLTRB(16, 18, 16, 14), child: Column(children: [
        _eyebrow(),
        if (story) Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [_art(), gapH(9), _title(), gapH(9), Flexible(child: LayoutBuilder(builder: (_, b) => _body(b.maxHeight)))])))
        else ...[Padding(padding: const EdgeInsets.only(top: 9), child: Row(children: [_art(), gapW(12), Expanded(child: _title())])), Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: LayoutBuilder(builder: (_, b) => Center(child: _body(b.maxHeight)))))],
        _foot(),
      ])))));

  bool get _night => look == 1;

  Widget _eyebrow() {
    if (_night) return T('Om Shanti', _mk(14, 18, w6), const Color(0xFFE7C27C));
    final t = look == 0 ? 'SMRITI · ${tr(d.date).toUpperCase()}' : tr('My purusharth today').toUpperCase();
    return T(t, _mk(11.5, 15, w6, _indic(t) ? 0 : 1.84), look == 0 ? const Color(0xFF6B4A10) : const Color(0xFF9A6E1E), raw: true, align: TextAlign.center);
  }

  Widget _art() {
    Widget soul(double s, bool ring, [Color glow = const Color(0xFFE7C27C)]) => CustomPaint(size: Size.square(s), painter: _SoulP(ring, glow));
    switch (look) {
      case 1: return SizedBox(width: story ? 110 : 80, height: story ? 92 : 76, child: OverflowBox(maxWidth: 110, maxHeight: 110, child: soul(story ? 110 : 96, true)));
      case 2:
        final w = story ? 132.0 : 96.0, s = story ? 58.0 : 46.0;
        return SizedBox(width: w, height: w * .65 + s - w * .15, child: Stack(alignment: Alignment.topCenter, children: [Positioned(bottom: 0, child: CustomPaint(size: Size(w, w * .65), painter: LotusPainter(const Color(0xFFB8862B), const Color(0xFFB8862B), 1, glow: false))), soul(s, false)]));
      default:
        final r = story ? 96.0 : 78.0;
        return SizedBox.square(dimension: r, child: Stack(alignment: Alignment.center, children: [Container(width: r * .957, height: r * .957, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: r * .057, color: const Color(0xFF6E4A0E)))), soul(r * .94, false, Colors.white)]));
    }
  }

  Widget _title() {
    final al = story ? TextAlign.center : TextAlign.start, n = d.rows.fold(0, (a, r) => a + r.times);
    final head = switch (look) { 1 => '${tr('Every drill done today')} ✨', 2 => tr('Light as a lotus, every drill done'), _ => n == 1 ? tr("Today's drill is complete") : n == 2 ? tr('Both drills complete today') : trf('All {n} drills complete today', {'n': n}) };
    final sub = switch (look) { 1 => tr('A few minutes of remembrance, every hour.'), 2 => tr('“Join me. A few minutes of remembrance, every day.”'), _ => '${tr('Waah bachche waah! Every remembrance counts.')} 🙏' };
    final (hc, sc, bc) = switch (look) { 1 => (const Color(0xFFFFF1C9), const Color(0xFFD8D2C6), const Color(0xFFCFC6B6)), 2 => (const Color(0xFF3A2606), const Color(0xFF7F5A12), const Color(0xFF7F5A12)), _ => (const Color(0xFF2E1E04), const Color(0xFF4A3305), const Color(0xFF5A3E0A)) };
    return Column(crossAxisAlignment: story ? CrossAxisAlignment.center : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      T(head, story ? _tiro(look == 2 ? 27 : 28, look == 2 ? 33 : look == 1 ? 36 : 34) : _tiro(look == 2 ? 20 : 21, look == 1 ? 26 : 25), hc, align: al, raw: true), gapH(story ? 5 : 3),
      T(sub, look == 2 ? _tiro(story ? 13.5 : 12.5, story ? 19 : 17, italic: true) : _mk(story ? 13.5 : 12.5, story ? 19 : 17, look == 0 ? w5 : FontWeight.w400), sc, align: al, raw: true),
      if (show.name && d.name.trim().isNotEmpty) Padding(padding: EdgeInsets.only(top: story ? 8 : 4), child: T(trf('Shared by {name}', {'name': d.name.trim()}), _mk(12.5, 17, w6), bc, raw: true)),
    ]);
  }

  /// The drill list and the totals: as many rows as fit in the space the title leaves, never running into the strip.
  Widget _body(double space) {
    final totals = show.minutes || (show.streak && d.streak > 0), gap = story ? 9.0 : 8.0, rowH = story ? 30.0 : 28.0;
    final fit = ((space - 8 - (totals ? 36 + gap : 0) + 1) / (rowH + 1)).floor(), cap = math.min(story ? 5 : 4, fit);
    final rows = d.rows.take(d.rows.length > cap ? math.max(0, cap - 1) : math.max(0, cap)).toList(), rest = d.rows.skip(rows.length).fold(0, (n, r) => n + r.times);
    final ink = _night ? const Color(0xFFFFF1C9) : const Color(0xFF2E1E04), muted = _night ? const Color(0xFFCFC6B6) : const Color(0xFF7F5A12), line = _night ? const Color(0x29E7C27C) : const Color(0x216E4A10);
    final tick = _night ? const Color(0xFFE7C27C) : const Color(0xFF2C6A66), on = _night ? const Color(0xFF2A1D05) : const Color(0xFFFFF8EC);
    BoxDecoration box(double r, int a) => BoxDecoration(color: _night ? const Color(0x12FFF8EC) : const Color(0xFFFFFDF6).withAlpha(a), borderRadius: BorderRadius.circular(r), border: Border.all(color: _night ? const Color(0x4DE7C27C) : const Color(0x386E4A10)));
    Widget total(String v, String l) => Expanded(child: Container(height: 34, padding: const EdgeInsets.symmetric(horizontal: 8), decoration: box(14, 0x8C), child: FittedBox(fit: BoxFit.scaleDown, child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          T(v, _mk(16, 22, w6), ink, raw: true), gapW(6), T(l, _mk(11.5, 15, w5), _night ? const Color(0xFFCFC6B6) : const Color(0xFF5A3E0A), raw: true)]))));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (show.list && d.rows.isNotEmpty && cap > 0) Container(decoration: box(16, 0x99), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) Container(height: 1, color: line), SizedBox(height: rowH, child: Row(children: [IconDisc(Icons.check_rounded, tick, on, size: 18, icons: 13), gapW(9), Expanded(child: T(r.name, _mk(story ? 14 : 13.5, 18, w6), ink, max: 1)),
          if (r.times > 1) Container(margin: const EdgeInsets.only(left: 9), padding: const EdgeInsets.symmetric(horizontal: 7), decoration: BoxDecoration(color: tick.withValues(alpha: .85), borderRadius: BorderRadius.circular(9)), child: T('×${r.times}', _mk(11.5, 18, w6), on, raw: true)), gapW(8), T('${r.minutes} min', _mk(12, 16, w5), muted)]))],
        if (rest > 0) ...[if (rows.isNotEmpty) Container(height: 1, color: line), SizedBox(height: rowH - 2, child: Row(children: [SizedBox(width: 18, child: T('···', _mk(12.5, 16, w6, 1), muted, raw: true)), gapW(9), T(rest == 1 ? tr('+1 more drill') : trf('+{n} more drills', {'n': rest}), _mk(12.5, 16, w6), muted, raw: true)]))]])),
      if (totals) ...[gapH(gap), Row(spacing: 8, children: [if (show.minutes) total(tr('${d.minutes} min'), tr('in remembrance')), if (show.streak && d.streak > 0) total(tr(d.streak == 1 ? '1 day' : '${d.streak} days'), tr('streak'))])],
    ]);
  }

  /// SMRITI's name, "Available on Play Store", and a QR code a friend can scan to install the app.
  Widget _foot() {
    final dark = look != 2, fg = dark ? const Color(0xFF2A1D05) : const Color(0xFFFFF8EC);
    return Container(padding: const EdgeInsets.fromLTRB(12, 9, 9, 9), decoration: BoxDecoration(color: dark ? const Color(0xFF1F1608) : const Color(0xFFFFFDF6), borderRadius: BorderRadius.circular(20), border: Border.all(color: dark ? const Color(0x59E7C27C) : const Color(0x73B8862B))), child: Row(children: [
      const CustomPaint(size: Size.square(44), painter: _AppIcon()), gapW(10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [T('SMRITI', _tiro(21, 24), dark ? const Color(0xFFFFF1C9) : const Color(0xFF2E1E04), raw: true), T('Rajyoga drills · Smriti Bells', _mk(11.5, 16, w5), dark ? const Color(0xFFCFC6B6) : const Color(0xFF7F5A12), max: 2), gapH(4),
        Container(padding: const EdgeInsets.fromLTRB(6, 2, 10, 2), decoration: BoxDecoration(color: dark ? const Color(0xFFE7C27C) : const Color(0xFF2C6A66), borderRadius: BorderRadius.circular(12)), child: FittedBox(fit: BoxFit.scaleDown, child: Row(children: [Icon(Icons.play_arrow_rounded, size: 15, color: fg), gapW(3), T('Available on Play Store', _mk(11.5, 18, w6), fg)])))])), gapW(8),
      Container(padding: const EdgeInsets.fromLTRB(5, 5, 5, 3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: dark ? null : Border.all(color: const Color(0x336E4A10))), child: Column(children: [CustomPaint(size: Size.square(story ? 80 : 66), painter: const QrPainter()), T('Scan to install', _mk(9.5, 12, w6), const Color(0xFF2E1E04), max: 1)])),
    ]));
  }
}

class _Back extends CustomPainter {
  const _Back(this.look, this.story);
  final int look;
  final bool story;
  @override
  void paint(Canvas k, Size s) {
    final r = Offset.zero & s;
    void fill(Gradient g) => k.drawRect(r, Paint()..shader = g.createShader(r));
    if (look == 1) {
      k.drawRect(r, Paint()..shader = ui.Gradient.radial(Offset(s.width / 2, s.height * .24), s.height * .7, const [Color(0xFF2E3F5C), Color(0xFF1A2536), Color(0xFF0C121B)], const [0, .45, 1]));
      var a = 5;
      double n() => (a = (a * 9301 + 49297) % 233280) / 233280;
      for (var i = 0; i < (story ? 70 : 50); i++) {
        final x = n() * s.width, y = n() * s.height, rad = .4 + n() * 1.1, o = .2 + n() * .55;
        k.drawCircle(Offset(x, y), rad, Paint()..color = const Color(0xFFFFF8EC).withValues(alpha: o));
      }
    } else if (look == 2) {
      fill(const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF8EA), Color(0xFFFBEBD0), Color(0xFFF3D9B0)], stops: [0, .55, 1]));
      final c = story ? Offset(s.width / 2, 110) : Offset(s.width * .2, 90);
      k.drawCircle(c, 200, Paint()..shader = ui.Gradient.radial(c, 200, const [Color(0xF2FFFFFF), Color(0x99FFF3D2), Color(0x00FFF3D2)], const [0, .35, .7]));
    } else {
      fill(const LinearGradient(begin: Alignment(-.6, -1), end: Alignment(.6, 1), colors: [Color(0xFFFBEFC8), Color(0xFFEBC77F), Color(0xFFC9973F), Color(0xFFA9762A)], stops: [0, .38, .78, 1]));
      fill(const LinearGradient(begin: Alignment.topLeft, end: Alignment(1, .1), colors: [Color(0x00FFFAE8), Color(0x73FFFAE8), Color(0x00FFFAE8)], stops: [.3, .45, .6]));
      for (final (x, y, z) in story ? [(300.0, 70.0, 9.0), (56.0, 120.0, 6.0), (320.0, 220.0, 5.0)] : [(334.0, 92.0, 7.0), (312.0, 30.0, 5.0)]) {
        final q = z * .22;
        k.drawPath(Path()..addPolygon([Offset(x, y - z), Offset(x + q, y - q), Offset(x + z, y), Offset(x + q, y + q), Offset(x, y + z), Offset(x - q, y + q), Offset(x - z, y), Offset(x - q, y - q)], true), Paint()..color = const Color(0xFFFFF8E4));
      }
    }
  }
  @override
  bool shouldRepaint(_Back old) => old.look != look;
}

class _SoulP extends CustomPainter {
  const _SoulP(this.ring, this.glow);
  final bool ring;
  final Color glow;
  @override
  void paint(Canvas k, Size s) {
    final u = s.width / 100, o = s.center(Offset.zero);
    if (ring) {
      for (final (r, w, a) in [(31, 1.2, .45), (44, 1.0, .2)]) {
        k.drawCircle(o, r * u, Paint()..style = PaintingStyle.stroke..strokeWidth = w * u..color = glow.withValues(alpha: a));
      }
    }
    k.drawCircle(o, 27 * u, Paint()..shader = ui.Gradient.radial(o, 27 * u, [const Color(0xFFFFFDF4), const Color(0xF2FFF1CC), glow.withValues(alpha: .32), glow.withValues(alpha: 0)], const [0, .2, .55, 1]));
    k.drawCircle(o, 5 * u, Paint()..color = const Color(0xFFFFFDF4));
  }
  @override
  bool shouldRepaint(_SoulP old) => false;
}

class _AppIcon extends CustomPainter {
  const _AppIcon();
  @override
  void paint(Canvas k, Size s) {
    final u = s.width / 108, o = s.center(Offset.zero);
    k.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(24 * u)), Paint()..color = const Color(0xFF2C6A66));
    k.drawCircle(o, 31 * u, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8 * u..color = const Color(0x73CFE8E3));
    k.drawCircle(o, 21 * u, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4 * u..color = const Color(0xBFCFE8E3));
    k.drawCircle(o, 11.2 * u, Paint()..color = const Color(0xFFF6E6C4));
    k.drawCircle(o, 5.4 * u, Paint()..color = const Color(0xFFE7C27C));
  }
  @override
  bool shouldRepaint(_AppIcon old) => false;
}

/// QR code for [playLink] (version 4, level L), rows of dark runs "x+width" separated by "/".
const qrRuns = '0+7,10+1,12+4,17+7,26+7/0+1,6+1,8+1,10+1,13+4,18+1,20+1,26+1,32+1/0+1,2+3,6+1,12+2,15+1,19+3,23+1,26+1,28+3,32+1/0+1,2+3,6+1,8+3,12+1,14+2,17+1,19+2,22+3,26+1,28+3,32+1/0+1,2+3,6+1,9+1,15+2,18+2,21+1,23+1,26+1,28+3,32+1/0+1,6+1,8+2,11+2,20+3,24+1,26+1,32+1/0+7,8+1,10+1,12+1,14+1,16+1,18+1,20+1,22+1,24+1,26+7/9+3,14+1,16+1,18+2,21+2/0+5,6+4,11+1,17+2,20+1,25+1,27+1,29+1,31+1/0+2,4+1,7+2,10+1,12+4,17+1,19+2,23+1,26+1,30+3/0+2,3+1,5+3,10+1,13+3,22+1,25+2,28+2,31+1/0+1,2+4,8+1,12+2,15+1,20+7,28+1,30+1/0+2,5+2,8+3,12+1,14+2,17+1,19+1,22+1,25+1,27+3/1+1,3+3,8+2,15+1,18+4,23+1,26+1,31+2/2+1,5+3,9+4,15+2,18+1,20+2,25+1,28+1,31+1/1+1,4+2,8+1,11+1,14+2,21+3,25+2,30+1/0+2,3+2,6+2,11+1,17+1,19+1,22+4,27+2,31+1/1+2,4+1,8+2,12+3,16+1,19+6,26+1,29+1,31+2/1+3,6+1,8+1,10+1,13+3,18+1,20+2,25+5,31+1/0+6,7+4,12+2,15+2,18+1,21+1,28+1,30+1/0+3,4+1,6+2,10+1,12+1,14+4,22+4,27+2,31+1/0+1,2+1,4+2,8+2,16+1,19+5,26+2,29+1,31+2/0+1,2+1,5+4,10+3,15+2,18+1,21+1,25+1,29+1,31+1/0+1,7+2,10+2,14+2,18+1,20+2,23+1,25+1,27+4/0+1,2+2,6+1,9+3,17+2,20+1,22+8,32+1/8+3,12+3,16+7,24+1,28+1,30+1,32+1/0+7,8+2,13+3,17+1,20+1,23+2,26+1,28+1,30+2/0+1,6+1,9+2,12+2,18+1,20+5,28+3/0+1,2+3,6+1,8+3,12+1,14+4,24+5,32+1/0+1,2+3,6+1,8+2,16+1,19+2,23+1,28+2,31+2/0+1,2+3,6+1,8+1,10+3,15+4,22+1,24+1,26+1,30+1/0+1,6+1,8+1,10+2,14+3,20+3,25+2,29+2/0+7,8+2,11+1,17+1,22+3,26+2,31+1';

class QrPainter extends CustomPainter {
  const QrPainter();
  @override
  void paint(Canvas k, Size s) {
    final rows = qrRuns.split('/'), m = (s.width * 3 / (rows.length + 4)).floorToDouble() / 3, o = (s.width - m * rows.length) / 2;
    k.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    final p = Paint()..color = const Color(0xFF111111)..isAntiAlias = false;
    for (final (y, row) in rows.indexed) {
      for (final r in row.split(',')) {
        final a = r.split('+');
        k.drawRect(Rect.fromLTWH(o + int.parse(a[0]) * m, o + y * m, int.parse(a[1]) * m, m), p);
      }
    }
  }
  @override
  bool shouldRepaint(QrPainter old) => false;
}

// ---------- the sheet ----------

const homeMessages = ['🙏 Om Shanti!\nToday I completed all my Rajyoga drills with the SMRITI app ✨\nJust a few minutes of remembrance, and the whole day felt lighter. Try it with me! 🌸'];
const officeMessages = [
  '🙏 Om Shanti!\nEven on a busy office day, I completed all my drills with SMRITI app ✨\nQuiet reminders, no disturbance, and so much peace inside. Try it too! 🌸',
  '🙏 Om Shanti!\nA full day of work, and still a full day of remembrance ✨\nSMRITI app makes it so easy to stay connected with Baba. Join me! 🌸',
];
const downloadLine = '📲 SMRITI is free to download on the Google Play Store!\nDownload it here:';

void showShareSheet(BuildContext context) => sheet(context, (_) => _ShareSheet(context), side: 0);

class _ShareSheet extends StatefulWidget {
  const _ShareSheet(this.page);
  final BuildContext page;
  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _pager = PageController(viewportFraction: .52), _story = GlobalKey(), _chat = [GlobalKey(), GlobalKey(), GlobalKey()], _custom = TextEditingController();
  late final Store _store = context.readStore;
  late final bool _office = liveMode(_store.s, Clock.now()) == LiveMode.office;
  late final List<String> _texts = _office ? officeMessages : homeMessages;
  int _look = 0, _msg = 0;
  bool _list = true, _min = true, _streak = true, _name = false, _picking = false, _busy = false;
  Map _apps = const {};

  @override
  void initState() {
    super.initState();
    Native.call<Map>('shareApps').then((m) { if (m != null && mounted) setState(() => _apps = m); });
  }
  @override
  void dispose() {
    _pager.dispose();
    _custom.dispose();
    super.dispose();
  }

  String get _message => _msg >= 0 ? tr(_texts[_msg]) : _custom.text.trim().isEmpty ? '${tr('Om Shanti')} 🙏' : _custom.text.trim();
  void _toast(String s) { if (widget.page.mounted) toast(widget.page, tr(s)); }

  Future<void> _share(String target) async {
    if (_busy) return;
    await Clipboard.setData(const ClipboardData(text: playLink));
    if (target == 'copy') {
      if (mounted) Navigator.pop(context);
      return _toast('Play Store link copied');
    }
    setState(() => _busy = true);
    // Status and Stories get the full-screen 9:16 picture; chats and other apps the 4:5 one, which they show whole.
    Uint8List? png;
    try {
      final key = target == 'status' || target == 'instagram' ? _story : _chat[_look], b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary, img = await b.toImage(pixelRatio: 3);
      png = (await img.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
      img.dispose();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    if (png == null) return _toast('Could not make the picture. Please try again.');
    if (target == 'status') _toast('In WhatsApp, choose “My status” at the top. The Play Store link is copied too: paste it if the caption is empty.');
    if (target == 'instagram') _toast('The Play Store link is copied: add it to your story with the link sticker.');
    final ok = await Native.call<bool>('share', {'png': png, 'text': '$_message\n${tr(downloadLine)} $playLink', 'target': target, 'title': tr('Share & inspire')});
    if (ok == false && target != 'more') _toast(target == 'instagram' ? 'Instagram is not installed' : 'WhatsApp is not installed');
  }

  Future<void> _askName() async {
    final t = TextEditingController(text: _store.s.prefs.shareName);
    await dialog(context, title: 'Your name', body: (x) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [T('Shown on the image as “Shared by …”.', Ty.label, x.c.inkMuted), gapH(10), SField(controller: t, max: 30, autofocus: true)]), actions: (x) => [
      textButton(x, 'Cancel', () => Navigator.pop(x)), textButton(x, 'Save', () { final n = t.text.trim(); if (n.isNotEmpty) { _store.prefs((p) => p.copyWith(shareName: n)); setState(() => _name = true); } Navigator.pop(x); })]);
  }

  @override
  Widget build(BuildContext context) {
    if (_picking) return _pick(context);
    final c = context.c, d = shareData(context.store, Clock.now()), show = ShareShow(list: _list, minutes: _min, streak: _streak, name: _name);
    Widget label(String s) => Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: Eyebrow(s, style: ts(11, 15, w5, 1.1)));
    Widget chip(String s, bool on, VoidCallback f) => SelectChip(s, on, f);
    Widget tile(String l, Widget icon, String target) => SizedBox(width: 64, child: InkWell(borderRadius: BorderRadius.circular(12), onTap: _busy ? null : () => _share(target), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [SizedBox.square(dimension: 52, child: icon), gapH(6), T(l, ts(12, 15, w5), c.ink, max: 1)]))));
    Widget own(IconData i) => DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: c.primaryContainer, border: Border.all(color: c.primary.withValues(alpha: .6))), child: Icon(i, color: c.onPrimaryContainer));
    final wa = _apps['whatsapp'] as Uint8List?, ig = _apps['instagram'] as Uint8List?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(left: 20, right: 8), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('Inspire others', _tiro(23, 28), c.ink), T("Share today's purusharth with a link to SMRITI", Ty.label, c.inkMuted)])), IconButton(onPressed: () => Navigator.pop(context), tooltip: tr('Close'), icon: Icon(Icons.close_rounded, color: c.inkMuted))])), gapH(4),
      SizedBox(height: 250, child: PageView.builder(controller: _pager, itemCount: 3, onPageChanged: (i) => setState(() => _look = i), itemBuilder: (_, i) {
        final on = i == _look;
        return GestureDetector(onTap: () => _pager.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Curves.easeOut), child: Center(child: AnimatedScale(scale: on ? 1 : .79, duration: const Duration(milliseconds: 200), child: AnimatedOpacity(opacity: on ? 1 : .45, duration: const Duration(milliseconds: 200),
            child: Container(width: 191, padding: const EdgeInsets.all(3), decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(width: 3, color: on ? const Color(0xFFE7C27C) : Colors.transparent)), child: ClipRRect(borderRadius: BorderRadius.circular(10), child: FittedBox(child: RepaintBoundary(key: _chat[i], child: ShareImage(i, d, show)))))))));
      })),
      // The story picture of the chosen look, drawn out of sight for Status and Stories.
      SizedBox(height: 0, child: OverflowBox(minWidth: 360, maxWidth: 360, minHeight: 640, maxHeight: 640, alignment: Alignment.topLeft, child: Transform.translate(offset: const Offset(-4000, 0), child: RepaintBoundary(key: _story, child: ShareImage(_look, d, show, story: true))))), gapH(8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) Container(margin: const EdgeInsets.symmetric(horizontal: 3), width: i == _look ? 18 : 8, height: 8, decoration: BoxDecoration(color: i == _look ? const Color(0xFFE7C27C) : c.outline, borderRadius: BorderRadius.circular(4))), gapW(6), T(_looks[_look], Ty.label, c.inkMuted)]),
      label('Show on the image'), Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Wrap(spacing: 7, runSpacing: 7, children: [chip('Drill list', _list, () => setState(() => _list = !_list)), chip('Minutes', _min, () => setState(() => _min = !_min)), chip('Streak', _streak, () => setState(() => _streak = !_streak)),
        chip('My name', _name, () { if (!_name && _store.s.prefs.shareName.isEmpty) { _askName(); } else { setState(() => _name = !_name); } })])),
      label('Message'), Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Tap(radius: 14, color: c.surfaceSunk, onTap: () => setState(() => _picking = true), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: Row(children: [Expanded(child: T(_message.replaceAll('\n', ' '), Ty.label, c.ink, max: 1, raw: true)), gapW(8), Icon(Icons.edit_rounded, size: 16, color: c.goldInk), gapW(3), T('Change', Ty.label, c.goldInk)])))),
      label('Share to'), Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (wa != null) ...[tile('WhatsApp', Image.memory(wa), 'whatsapp'), tile('Status', Stack(clipBehavior: Clip.none, children: [Positioned.fill(child: Image.memory(wa)), Positioned(right: -5, bottom: -5, child: Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFECE6DC), border: Border.all(width: 2, color: c.surface)), child: const Icon(Icons.donut_large_rounded, size: 14, color: Color(0xFF1A2022))))]), 'status')],
        if (ig != null) tile('Story', Image.memory(ig), 'instagram'), tile('Copy link', own(Icons.link_rounded), 'copy'), tile('More', own(Icons.more_horiz_rounded), 'more')])), gapH(10),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.content_copy_rounded, size: 15, color: c.inkMuted), gapW(6), Flexible(child: T('The Play Store link is copied automatically when you share', ts(12, 16, w5), c.inkMuted))])),
    ]);
  }

  Widget _pick(BuildContext context) {
    final c = context.c;
    Widget choice(int i, Widget child) {
      final on = _msg == i;
      return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 7), child: Tap(radius: 16, color: on ? const Color(0x1FE7C27C) : c.surfaceSunk, border: Border.all(width: 1.5, color: on ? const Color(0xFFE7C27C) : Colors.transparent), onTap: () => setState(() => _msg = i), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [RadioDot(on), gapW(10), Expanded(child: child)]))));
    }
    return PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) setState(() => _picking = false); }, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(left: 6, right: 20), child: Row(children: [IconButton(onPressed: () => setState(() => _picking = false), tooltip: tr('Back'), icon: Icon(Icons.arrow_back_rounded, color: c.ink)), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T('Choose a message', _tiro(22, 28), c.ink), T(_office ? 'Office Mode messages · in your app language' : 'Home Mode messages · in your app language', ts(12.5, 17, w5), c.inkMuted)]))])), gapH(8),
      for (final (i, m) in _texts.indexed) choice(i, T(m, ts(13.5, 19), c.ink)),
      choice(-1, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [Expanded(child: T('Write your own', ts(14, 20, w6), c.ink)), Icon(Icons.edit_rounded, size: 18, color: c.inkMuted)]), if (_msg == -1) ...[gapH(8), SField(controller: _custom, hint: 'Type your message', max: 200, lines: 2, onChanged: (_) => setState(() {})), gapH(4), T('${_custom.text.length} / 200', Ty.label, c.inkMuted, raw: true)]])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [Icon(Icons.link_rounded, size: 17, color: c.inkMuted), gapW(8), Expanded(child: T('The Play Store link is added at the end automatically.', ts(12.5, 17, w5), c.inkMuted))])), gapH(12),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Tap(radius: 25, color: const Color(0xFFE7C27C), onTap: () => setState(() => _picking = false), child: SizedBox(height: 50, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.check_rounded, size: 20, color: Color(0xFF2A1D05)), gapW(6), T('Use this message', ts(15, 20, w6), const Color(0xFF2A1D05))])))),
    ]));
  }
}
