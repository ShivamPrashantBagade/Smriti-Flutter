import 'dart:math' as math;

import 'package:flutter/material.dart';

const _confetti = [Color(0xFFE7C27C), Color(0xFFB8862B), Color(0xFFF6E6C4), Color(0xFF2C6A66), Color(0xFF8FD0C8), Color(0xFFF0A070), Color(0xFF9CCAA2), Color(0xFFFFF4D8)];

class _Piece {
  _Piece(math.Random r, int i) {
    double f() => r.nextDouble();
    px = .02 + f() * .96;
    py = .02 + f() * .40;
    ox = px < .34 ? 0 : px > .66 ? 1 : .5;
    oy = ox == .5 ? .46 : .40;
    delay = (i % 3) * .28 + f() * .12;
    rise = .9 + f() * .5;
    fall = 3.6 + f() * 1.6;
    color = _confetti[r.nextInt(_confetti.length)];
    shape = r.nextInt(3);
    w = 7 + f() * 6;
    h = 3.5 + f() * 2.5;
    rot = f() * 6.28;
    spin = (f() - .5) * 5.2;
    flip = 1.6 + f() * 2.6;
    phase = f() * 6.28;
    sway = 10 + f() * 16;
    hz = .25 + f() * .35;
  }
  late double px, py, ox, oy, delay, rise, fall, w, h, rot, spin, flip, phase, sway, hz;
  late Color color;
  late int shape;
}

/// A slow, generous confetti celebration: three soft poppers fill the upper half of the screen, then the pieces drift
/// down and fade past the middle. About 7 seconds. Plays once each time [trigger] changes to a new value above 0.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst(this.trigger, {super.key});
  final int trigger;
  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  static const life = 7.2;
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 7200));
  List<_Piece> _p = const [];
  @override
  void didUpdateWidget(ConfettiBurst old) {
    super.didUpdateWidget(old);
    if (widget.trigger > old.trigger) {
      final r = math.Random(widget.trigger * 7919);
      _p = List.generate(190, (i) => _Piece(r, i));
      _t.forward(from: 0);
    }
  }
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => IgnorePointer(child: CustomPaint(size: Size.infinite, painter: _Confetti(_t, () => _p)));
}

class _Confetti extends CustomPainter {
  _Confetti(this.t, this.pieces) : super(repaint: t);
  final AnimationController t;
  final List<_Piece> Function() pieces;
  @override
  void paint(Canvas canvas, Size s) {
    const life = _ConfettiBurstState.life;
    final time = t.value * life;
    if (time <= 0 || time >= life) return;
    final end = (1 - (time - (life - .7)) / .7).clamp(0.0, 1.0);
    for (final p in pieces()) {
      final lt = time - p.delay;
      if (lt <= 0) continue;
      double x, y;
      if (lt < p.rise) {
        final u = lt / p.rise, e = 1 - math.pow(1 - u, 3);
        x = (p.ox + (p.px - p.ox) * e) * s.width;
        y = (p.oy + (p.py - p.oy) * e) * s.height - math.sin(u * math.pi) * .05 * s.height;
      } else {
        final ft = lt - p.rise, u = ft / p.fall;
        x = p.px * s.width + math.sin(ft * p.hz * 6.28 + p.phase) * p.sway * math.min(u, 1);
        y = (p.py + (.68 - p.py) * (.35 * u + .65 * u * u)) * s.height;
      }
      final a = math.min(lt / .12, 1.0) * (1 - ((y / s.height - .42) / .22).clamp(0.0, 1.0)) * end;
      if (a <= .01) continue;
      final paint = Paint()..color = p.color.withValues(alpha: a);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rot + p.spin * lt);
      canvas.scale(.25 + .75 * math.cos(lt * p.flip + p.phase).abs(), 1);
      final r = Rect.fromCenter(center: Offset.zero, width: p.w, height: p.h);
      switch (p.shape) {
        case 0: canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(1.2)), paint);
        case 1: canvas.drawCircle(Offset.zero, 2.8, paint);
        default: canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: p.w, height: p.h * 1.2), paint);
      }
      canvas.restore();
    }
  }
  @override
  bool shouldRepaint(_Confetti old) => false;
}

/// The glowing outline lotus: a soft gold glow under a fine core line, on a gentle water line.
class LotusPainter extends CustomPainter {
  LotusPainter(this.gold, this.core, this.appear, {this.glow = true});
  final bool glow;
  final Color gold, core;
  final double appear;
  static Path _petal(List<double> p) => Path()
    ..moveTo(p[0], p[1])
    ..cubicTo(p[2], p[3], p[4], p[5], p[6], p[7])
    ..cubicTo(p[8], p[9], p[10], p[11], p[0], p[1])
    ..close();
  static final _petals = [
    _petal([100, 112, 82, 82, 86, 42, 100, 16, 114, 42, 118, 82]), _petal([100, 112, 70, 98, 52, 68, 56, 38, 79, 50, 95, 78]),
    _petal([100, 112, 130, 98, 148, 68, 144, 38, 121, 50, 105, 78]), _petal([100, 112, 62, 110, 30, 90, 18, 64, 48, 62, 82, 84]),
    _petal([100, 112, 138, 110, 170, 90, 182, 64, 152, 62, 118, 84]),
  ];
  @override
  void paint(Canvas canvas, Size s) {
    final k = math.min(s.width / 200, s.height / 135);
    canvas.save();
    canvas.translate((s.width - 200 * k) / 2, (s.height - 135 * k) / 2 + 4 * k);
    canvas.scale(k);
    final sc = 1.06 - .06 * appear;
    canvas.translate(100, 70);
    canvas.scale(sc);
    canvas.translate(-100, -70);
    Paint p(double w, Color c, double a) => Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round..strokeWidth = w..color = c.withValues(alpha: a * appear);
    final halo = p(7.2, gold, .8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final x in glow ? _petals : const <Path>[]) {
      canvas.drawPath(x, halo);
    }
    for (final x in _petals) {
      canvas.drawPath(x, p(2.4, core, 1));
    }
    canvas.drawPath(Path()..moveTo(44, 116)..quadraticBezierTo(100, 126, 156, 116), p(2.4, gold, .7));
    canvas.restore();
  }
  @override
  bool shouldRepaint(LotusPainter old) => old.appear != appear || old.gold != gold;
}
