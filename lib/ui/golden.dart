import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/content.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import 'kit.dart';
import 'theme.dart';

final _eb = ts(11.5, 14, w6, 1.38), _hd = ts(26, 32, w6), _bd = ts(15, 22, w5), _small = ts(12.5, 16, w6);
const _r26 = BorderRadius.all(Radius.circular(26));

/// The golden all-done card on Today. [index] counts the days the user has finished every drill, so the design and the
/// words move on by one each such day and stay the same for the rest of that day.
class GoldenCard extends StatelessWidget {
  const GoldenCard(this.index, this.count, this.minutes, {super.key, this.onShare});
  final int index, count, minutes;
  final VoidCallback? onShare;
  @override
  Widget build(BuildContext context) {
    final t = Content.golden[index % Content.golden.length];
    String f(String k) => ((t[k] ?? '') as String).replaceAll('{n}', '$count');
    final eb = tr(f('eyebrow')).toUpperCase(), hd = f('heading'), bd = f('body'), dark = context.c.dark;
    return switch (index % 4) { 0 => _halo(eb, hd, bd, dark), 1 => _medallion(eb, hd, bd, dark), 2 => _ornate(eb, hd, bd, dark), _ => _glow(eb, hd, bd, dark) };
  }

  static List<BoxShadow> _shadow(Color c, double b) => [BoxShadow(color: c.withValues(alpha: .28), blurRadius: b * 1.6, offset: Offset(0, b / 2))];

  Widget _halo(String eb, String hd, String bd, bool dark) {
    final g = dark ? const Color(0xFFE7C27C) : const Color(0xFFB8862B), ebC = dark ? g : const Color(0xFF8A6418);
    final hdC = dark ? const Color(0xFFFFF1C9) : const Color(0xFF3A2606), bdC = dark ? const Color(0xFFD8CDB4) : const Color(0xFF5A4416);
    return Container(padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
        decoration: BoxDecoration(borderRadius: _r26, border: Border.all(color: dark ? const Color(0x8CE7C27C) : const Color(0x73B8862B)), boxShadow: _shadow(g, dark ? 10 : 6),
            gradient: RadialGradient(center: Alignment.topCenter, radius: 1.1, stops: const [0, .6, 1],
                colors: dark ? const [Color(0xFF4A3814), Color(0xFF1E170B), Color(0xFF140F08)] : const [Color(0xFFFFFFFF), Color(0xFFFFF6DE), Color(0xFFF8E7BE)])),
        child: Column(children: [
          CustomPaint(size: const Size(120, 70), painter: _Sun(g)), gapH(4),
          T(eb, _eb, ebC, raw: true, align: TextAlign.center), gapH(6),
          T(hd, _hd, hdC, align: TextAlign.center), gapH(8),
          T(bd, _bd, bdC, align: TextAlign.center), gapH(14),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
            for (var i = 0; i < count.clamp(1, 8); i++) Container(width: 22, height: 5, decoration: BoxDecoration(color: g, borderRadius: BorderRadius.circular(3))),
            T('$count of $count drills', _small, ebC),
          ]),
          if (onShare != null) _ShareRow(bdC, ebC.withValues(alpha: .3), dark, onShare!),
        ]));
  }

  Widget _medallion(String eb, String hd, String bd, bool dark) => Container(padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(borderRadius: _r26, border: Border.all(color: dark ? const Color(0x8CFFF4D6) : const Color(0x73B8862B)), boxShadow: _shadow(const Color(0xFFE7C27C), 10),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, stops: [0, .4, 1], colors: [Color(0xFFF7E2A6), Color(0xFFE7C27C), Color(0xFFC99A3A)])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 84, height: 97, child: CustomPaint(painter: _Medal(), child: Padding(padding: const EdgeInsets.only(top: 28),
              child: T('$count/$count', _hd.copyWith(fontSize: 20, height: 1.1), const Color(0xFF3A2606), align: TextAlign.center, raw: true)))),
          gapW(14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(eb, _eb, const Color(0xFF6B4A10), raw: true), gapH(6), T(hd, ts(24, 30, w6), const Color(0xFF2E1E04))])),
        ]),
        gapH(12), T(bd, _bd, const Color(0xFF4A3305)),
        if (onShare != null) _ShareRow(const Color(0xFF5A3E0A), const Color(0x406E4A10), false, onShare!),
      ]));

  Widget _ornate(String eb, String hd, String bd, bool dark) {
    final c = dark ? const Color(0xFFE7C27C) : const Color(0xFFB8862B);
    final hdC = dark ? const Color(0xFFFFF1C9) : const Color(0xFF3A2606), bdC = dark ? const Color(0xFFD8CDB4) : const Color(0xFF5A4416);
    return DecoratedBox(decoration: BoxDecoration(borderRadius: _r26, color: dark ? const Color(0xFF241A0B) : const Color(0xFFFFF9EC), boxShadow: _shadow(c, dark ? 4 : 8)),
        child: CustomPaint(painter: _Ornament(c), child: Padding(padding: const EdgeInsets.all(26), child: SizedBox(width: double.infinity, child: Column(children: [
          T(eb, _eb, c, raw: true, align: TextAlign.center), gapH(8),
          T(hd, _hd, hdC, align: TextAlign.center), gapH(10),
          T(bd, _bd, bdC, align: TextAlign.center), gapH(14),
          T('✦ $count OF $count COMPLETE ✦', _small.copyWith(letterSpacing: 1), c, align: TextAlign.center),
          if (onShare != null) _ShareRow(bdC, c.withValues(alpha: .3), dark, onShare!),
        ])))));
  }

  Widget _glow(String eb, String hd, String bd, bool dark) {
    final hdC = dark ? const Color(0xFFFFF1C9) : const Color(0xFF3A2606), bdC = dark ? const Color(0xFFD8CDB4) : const Color(0xFF5A4416);
    final cnt = dark ? const Color(0xFFE7C27C) : const Color(0xFF8A6418);
    return Container(padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(borderRadius: _r26, boxShadow: _shadow(const Color(0xFFE7C27C), 12), gradient: const SweepGradient(transform: GradientRotation(110 * math.pi / 180),
            colors: [Color(0xFFB8862B), Color(0xFFFFF1C9), Color(0xFFE7C27C), Color(0xFF8F6417), Color(0xFFF6D58E), Color(0xFFB8862B)])),
        child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: dark ? const [Color(0xFF1E1A12), Color(0xFF121010)] : const [Color(0xFFFFFDF6), Color(0xFFFFF4DA)])),
          child: CustomPaint(painter: _Sparks(dark ? const Color(0xFFF3D58E) : const Color(0xFFC99A3A)), child: Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFFF3D58E), Color(0xFFC99A3A)])),
                      child: T(eb, _eb.copyWith(letterSpacing: 1.15), const Color(0xFF2A1D05), raw: true)),
                  gapH(10), T(hd, _hd, hdC),
                ])),
                gapW(12),
                Container(width: 62, height: 62, padding: const EdgeInsets.all(5), decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x2EE7C27C)),
                    child: const DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xFFF6D58E), Color(0xFFC99A3A)])),
                        child: Icon(Icons.check_rounded, size: 28, color: Color(0xFF2A1D05)))),
              ]),
              gapH(8), T(bd, _bd, bdC), gapH(12), T('$count of $count drills · $minutes min in remembrance', _small, cnt),
              if (onShare != null) _ShareRow(bdC, cnt.withValues(alpha: .3), dark, onShare!),
            ])))));
  }
}

/// "Your effort can inspire someone today" with the Share & inspire button; it glows softly three times at first.
class _ShareRow extends StatefulWidget {
  const _ShareRow(this.text, this.line, this.dark, this.onShare);
  final Color text, line;
  final bool dark;
  final VoidCallback onShare;
  @override
  State<_ShareRow> createState() => _ShareRowState();
}

class _ShareRowState extends State<_ShareRow> with SingleTickerProviderStateMixin {
  late final _g = AnimationController(vsync: this, duration: const Duration(milliseconds: 5400))..forward();
  @override
  void dispose() {
    _g.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final bg = widget.dark ? const Color(0xFFE7C27C) : const Color(0xFF3A2606), fg = widget.dark ? const Color(0xFF2A1D05) : const Color(0xFFFFF1C9);
    return Column(children: [
      gapH(14), Container(height: 1, color: widget.line), gapH(12),
      Row(children: [
        Expanded(child: T('Your effort can inspire someone today', ts(13, 17, w5), widget.text)), gapW(10),
        AnimatedBuilder(animation: _g, builder: (_, child) {
          final k = _g.isCompleted ? 0.0 : math.sin(_g.value * 3 * math.pi).abs();
          return DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: const Color(0xFFE7C27C).withValues(alpha: .55 * k), spreadRadius: 3 * k)]), child: child);
        }, child: Material(color: bg, borderRadius: BorderRadius.circular(20), child: InkWell(borderRadius: BorderRadius.circular(20), onTap: () { Native.tick(); widget.onShare(); },
            child: Container(height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.ios_share_rounded, size: 18, color: fg), gapW(6), T('Share & inspire', ts(14, 18, w6), fg, max: 1)]))))),
      ]),
    ]);
  }
}

void _spark(Canvas k, double x, double y, double s, Color c) => k.drawPath(Path()..moveTo(x, y - s)..lineTo(x + s * .22, y - s * .22)..lineTo(x + s, y)..lineTo(x + s * .22, y + s * .22)
  ..lineTo(x, y + s)..lineTo(x - s * .22, y + s * .22)..lineTo(x - s, y)..lineTo(x - s * .22, y - s * .22)..close(), Paint()..color = c);

abstract class _Still extends CustomPainter {
  @override
  bool shouldRepaint(CustomPainter old) => true;
}

class _Sun extends _Still {
  _Sun(this.g);
  final Color g;
  @override
  void paint(Canvas k, Size s) {
    const o = Offset(60, 42);
    final line = Paint()..color = g.withValues(alpha: .55)..strokeWidth = 1.4..strokeCap = StrokeCap.round;
    for (var i = 0; i < 13; i++) {
      final a = math.pi + (i + 1) * math.pi / 14, d = Offset(math.cos(a), math.sin(a));
      k.drawLine(o + d * 24, o + d * 40, line);
    }
    k.drawCircle(o, 20, Paint()..shader = RadialGradient(stops: const [0, .25, .6, 1], colors: [const Color(0xFFFFFDF4), const Color(0xFFFFF3D2), g.withValues(alpha: .35), g.withValues(alpha: 0)])
        .createShader(Rect.fromCircle(center: o, radius: 20)));
    k.drawCircle(o, 3.4, Paint()..color = const Color(0xFFFFFDF4));
    k.drawPath(Path()..moveTo(18, 60)..quadraticBezierTo(60, 52, 102, 60), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = g.withValues(alpha: .5));
  }
}

class _Medal extends _Still {
  @override
  void paint(Canvas k, Size s) {
    k.save();
    k.scale(s.width / 90, s.height / 104);
    Path poly(List<double> p) {
      final x = Path()..moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        x.lineTo(p[i], p[i + 1]);
      }
      return x..close();
    }
    k.drawPath(poly([30, 64, 22, 100, 36, 92, 44, 102, 48, 66]), Paint()..color = const Color(0xFF8F2A1E));
    k.drawPath(poly([60, 64, 68, 100, 54, 92, 46, 102, 42, 66]), Paint()..color = const Color(0xFFA8382A));
    const o = Offset(45, 42);
    k.drawCircle(o, 38, Paint()..color = const Color(0xFFB8862B));
    final dash = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0x99FFF1C9);
    for (var a = 0.0; a < math.pi * 2; a += 5 / 38) {
      k.drawArc(Rect.fromCircle(center: o, radius: 38), a, 2 / 38, false, dash);
    }
    k.drawCircle(o, 30, Paint()..shader = const RadialGradient(center: Alignment(-.2, -.3), radius: .5, stops: [0, .6, 1], colors: [Color(0xFFFFF6DC), Color(0xFFF3D58E), Color(0xFFD4A548)])
        .createShader(Rect.fromCircle(center: o, radius: 30)));
    _spark(k, 80, 10, 6, const Color(0xFFFFF8E4));
    _spark(k, 8, 70, 4, const Color(0xFFFFF8E4));
    k.restore();
  }
}

class _Ornament extends _Still {
  _Ornament(this.c);
  final Color c;
  @override
  void paint(Canvas k, Size s) {
    void rr(double inset, double r, double a, double w) => k.drawRRect(RRect.fromRectAndRadius((Offset.zero & s).deflate(inset), Radius.circular(r)),
        Paint()..style = PaintingStyle.stroke..strokeWidth = w..color = c.withValues(alpha: a));
    rr(6, 20, .7, 1.2);
    rr(12, 16, .35, 1);
    final corner = Path()..moveTo(10, 34)..lineTo(10, 14)..quadraticBezierTo(10, 10, 14, 10)..lineTo(34, 10);
    final leaf = Path()..moveTo(16, 16)..cubicTo(22, 16, 26, 20, 26, 26)..cubicTo(20, 26, 16, 22, 16, 16)..close();
    for (final (x, y) in [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
      k.save();
      k.translate(x > 0 ? 4 : s.width - 4, y > 0 ? 4 : s.height - 4);
      k.scale(x, y);
      k.drawPath(corner, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = c);
      k.drawPath(leaf, Paint()..color = c.withValues(alpha: .85));
      k.drawCircle(const Offset(30, 12), 1.6, Paint()..color = c);
      k.drawCircle(const Offset(12, 30), 1.6, Paint()..color = c);
      k.restore();
    }
  }
}

class _Sparks extends _Still {
  _Sparks(this.c);
  final Color c;
  @override
  void paint(Canvas k, Size s) {
    final u = s.width / 324;
    for (final (x, y, r) in [(250, 30, 5.0), (300, 70, 3.5), (280, 150, 4.0), (30, 170, 3.0), (200, 190, 3.5), (140, 22, 2.5)]) {
      if (y * u < s.height) _spark(k, x * u, y * u, r * u, c);
    }
  }
}
