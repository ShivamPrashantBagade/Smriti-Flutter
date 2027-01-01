import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/content.dart';
import '../core/native.dart';
import '../core/store.dart';
import '../data/logic.dart';
import '../data/media.dart';
import '../data/models.dart';
import '../data/time.dart';
import 'effects.dart';
import 'kit.dart';
import 'scene.dart';
import 'theme.dart';

/// The drill moment: full-screen reminder → session → completion. On Android it lives in its own screen over the lock
/// screen (entry point drillMain); on the iPhone it is a page over the app.
class DrillHost extends StatefulWidget {
  const DrillHost({super.key, this.args});
  final Map? args;
  @override
  State<DrillHost> createState() => _DrillHostState();
}

enum _Stage { reminder, session, complete }

class _DrillHostState extends State<DrillHost> with WidgetsBindingObserver {
  late final Store _store = context.readStore;
  final _off = <void Function()>[];
  String? _id;
  _Stage _stage = _Stage.reminder;
  int _shownAt = 0;
  Timer? _expiry;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _off.add(Native.on('drill', (a) => _handle(a as Map)));
    WidgetsBinding.instance.addPostFrameCallback((_) => _handle(widget.args ?? _store.drillArgs ?? const {}));
  }

  @override
  void dispose() {
    _expiry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    for (final f in _off) {
      f();
    }
    Native.call('ringing', false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back on screen after its time: an unanswered reminder closes at once.
    if (state == AppLifecycleState.resumed) _closeIfExpired();
  }

  void _close({bool main = false, String? route}) {
    if (_closed) return;
    _closed = true;
    _expiry?.cancel();
    if (_store.ios) {
      Navigator.of(context).pop();
      if (route != null) Home.go(homeContext!, 3);
    } else {
      Native.call('closeDrill', {'main': main, 'route': route});
    }
  }

  void _handle(Map a) {
    if (!mounted) return;
    _closed = false;
    Native.call('stopBells');
    final s = _store.s, id = a['id'] as String? ?? s.active?.drillId, stage = a['stage'] as int? ?? 0, recents = a['recents'] == true;
    final d = _store.find(id);
    if (d == null) return _close();
    if (_store.ios) Native.call('drillShown', id);
    final office = a['office'] is bool ? a['office'] as bool : liveMode(s, Clock.now()) == LiveMode.office;
    if (s.active?.drillId == id) {
      setState(() { _id = id; _stage = _Stage.session; });   // already running: always return to it
    } else if (stage == 1 && !recents) {
      _store.startSession(d, office);
      setState(() { _id = id; _stage = _Stage.session; });
    } else if (stage != 0 || (s.masterOff?.isOff(Clock.ms()) ?? false)) {
      _close();   // that drill has ended since, or Smriti is off
    } else {
      final at = (a['at'] as num?)?.toInt() ?? 0;
      setState(() { _id = id; _stage = _Stage.reminder; _shownAt = at > 0 && (recents || _store.ios) ? at : Clock.ms(); });
      if (_closeIfExpired()) return;
      if (a['direct'] == true) {
        // Opened straight from the alarm, with no notification: the gentle cue comes from here.
        if (s.prefs.sound) Native.call('chime', _store.s.prefs.notifSound);
        if (s.prefs.vibration) Native.call('haptic', 'taps');
      }
    }
    _ringing();
  }

  void _ringing() => Native.call('ringing', _stage == _Stage.reminder || (_stage == _Stage.session && _store.s.active?.isPaused == false));

  bool _closeIfExpired() {
    _expiry?.cancel();
    final d = _store.find(_id);
    if (_stage != _Stage.reminder || d == null || _closed) return false;
    final at = reminderClosesAt(_store.s, d, _shownAt), now = Clock.ms();
    if (now >= at) {
      Native.call('log', 'reminder screen closed unattended: ${d.name}');
      _close();
      return true;
    }
    _expiry = Timer(Duration(milliseconds: math.min(at - now, 1800000) + 500), _closeIfExpired);
    return false;
  }

  void _complete(Drill d, int sec, bool office) {
    final p = _store.s.prefs;
    setState(() => _stage = _Stage.complete);
    _store.completeSession(d.id, sec);
    if (!office && p.sound) Native.call('chime', _store.s.prefs.notifSound);
    if (p.vibration && p.haptics) Native.call('haptic', office ? 'pulseLong' : 'pulse');
    _ringing();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.store.s, d = _store.find(_id);
    if (d == null) return const ColoredBox(color: Colors.black);
    // Night Reflection is always dark.
    final pal = d.category == Category.REFLECTION ? night : context.c, active = st.active, animate = !_store.reducedMotion;
    Widget body;
    switch (_stage) {
      case _Stage.reminder:
        void later() { _store.snooze(d.id); _close(); }
        body = PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) later(); }, child: ReminderScreen(d, animate: animate,
            onBegin: () => _handle({'id': d.id, 'stage': 1, 'office': liveMode(st, Clock.now()) == LiveMode.office}), onLater: later,
            onCancel: () { _store.skipToday(d.id); _close(); }));
      case _Stage.session:
        if (active == null || active.drillId != d.id) {
          WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && _stage == _Stage.session) _close(); });
          body = const ColoredBox(color: Colors.black);
        } else {
          body = SessionScreen(d, active, key: ValueKey(active.startedAt), animate: animate, onPause: () { _store.pause(); _ringing(); },
              onResume: () { Native.call('stopBells'); _store.resume(); _ringing(); }, onComplete: (sec) => _complete(d, sec, active.office),
              onPartial: (sec) { _store.completeSession(d.id, sec, full: false); _close(main: true); }, onAbandon: () { _store.abandonSession(); _close(); });
        }
      case _Stage.complete:
        body = PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) _close(main: true); },
            child: CompleteScreen(d, onBack: () => _close(main: true), onJourney: () => _close(main: true, route: 'journey')));
    }
    return Bars(lightIcons: _stage != _Stage.complete || pal.dark, child: PaletteScope(palette: pal, lang: st.prefs.language, child: Theme(data: smritiTheme(pal), child: Scaffold(backgroundColor: LiveScene.stage ? Colors.transparent : Colors.black, body: body))));
  }
}

// ---------- reminder ----------

class ReminderScreen extends StatelessWidget {
  const ReminderScreen(this.d, {super.key, required this.onBegin, required this.onLater, required this.onCancel, this.animate = true});
  final Drill d;
  final VoidCallback onBegin, onLater, onCancel;
  final bool animate;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(tween: Tween(begin: 0.0, end: 1.0), duration: Duration(milliseconds: animate ? 600 : 0), curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(opacity: v, child: child), child: Stack(fit: StackFit.expand, children: [
    LiveScene(sceneOf(d.theme), still: !animate, showPoster: false),
    // A veil that keeps the words readable; the middle of the scene stays clear.
    const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, .3, .52, .72, 1],
        colors: [Color(0xD10E1416), Color(0x800E1416), Color(0x1F0E1416), Color(0x800E1416), Color(0xE60E1416)]))),
    SafeArea(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [CustomPaint(size: const Size.square(22), painter: _MiniMark()), gapW(8), const Eyebrow('SMRITI', color: Palette.veilMuted)]),
      gapH(40), const Eyebrow('Time for your drill', color: Palette.veilMuted), gapH(10),
      T(d.name, ts(40, 44.16, w6), Palette.veilInk), gapH(16),
      Container(height: 30, padding: const EdgeInsets.fromLTRB(10, 0, 12, 0), decoration: BoxDecoration(color: const Color(0x6B0E1416), borderRadius: BorderRadius.circular(15)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.timer_outlined, size: 14, color: Palette.veilMuted), gapW(6), T('${d.duration} min', Ty.label, Palette.veilMuted)])),
      const Spacer(),
      SizedBox(width: double.infinity, child: SButton('Begin drill', onBegin, kind: Btn.immersive, icon: Icons.play_arrow_rounded, large: true)), gapH(12),
      Row(spacing: 10, children: [Expanded(child: _Glass(Icons.alarm, 'Remind in 10 min', onLater)), Expanded(child: _Glass(Icons.cancel_outlined, 'Cancel drill', onCancel))]),
    ]))),
  ]));
}

class _MiniMark extends CustomPainter {
  @override
  void paint(Canvas k, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2;
    Paint p(double w, double a) => Paint()..style = PaintingStyle.stroke..strokeWidth = w..color = Palette.veilInk.withValues(alpha: a);
    k.drawCircle(o, r - 1, p(1, .5));
    k.drawCircle(o, r * .6, p(1.2, .8));
    k.drawCircle(o, r * .28, Paint()..color = const Color(0xFFE7C27C));
  }
  @override
  bool shouldRepaint(_MiniMark old) => false;
}

class _Glass extends StatelessWidget {
  const _Glass(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(radius: 25, strong: true, color: const Color(0x590E1416), border: Border.all(color: Palette.veilInk.withValues(alpha: .4)), onTap: onTap,
      child: SizedBox(height: 50, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: FittedBox(fit: BoxFit.scaleDown, child: Row(children: [
        Icon(icon, size: 17, color: Palette.veilInk), gapW(7), T(label, ts(15, 20, w6), Palette.veilInk, max: 1)])))));
}

// ---------- session ----------

String mmss(int sec) => '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

/// The drill in progress. The screen stays on, the scene and music loop for as long as the drill runs, and ending at 80%
/// or more of the time marks it complete. It closes gently: the music fades, the scene dims, and a line invites you back.
class SessionScreen extends StatefulWidget {
  const SessionScreen(this.d, this.active, {super.key, required this.onPause, required this.onResume, required this.onComplete, required this.onPartial, required this.onAbandon, this.animate = true});
  final Drill d;
  final ActiveSession active;
  final bool animate;
  final VoidCallback onPause, onResume, onAbandon;
  final void Function(int) onComplete, onPartial;
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> with WidgetsBindingObserver {
  static const _manualMs = 3400;
  late final _total = widget.d.duration * 60;
  late final _fadeMs = (_total * 150).clamp(4000, 10000);
  late final _music = musicOf(widget.d.music);
  // Office mode: the music is there but starts muted; one tap on the speaker brings it in.
  late bool _muted = widget.active.office;
  late double _userLevel = _muted ? 0 : 1;
  double _fadeIn = 0, _sent = -1;
  int _now = Clock.ms(), _last = Clock.ms(), _closingAt = 0, _closingSec = 0;
  bool _done = false, _away = false;
  late final Store _store = context.readStore;
  String _endLine = '';
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Native.call('keepOn', true);
    if (!_music.silent) {
      Native.call('musicOpen', _music.key);
      Native.call('musicPlay', !widget.active.isPaused);
    }
    Content.nextEndLine().then((l) { if (mounted) setState(() => _endLine = l); });
    _run();
  }

  @override
  void didUpdateWidget(SessionScreen old) {
    super.didUpdateWidget(old);
    if (old.active.isPaused != widget.active.isPaused && !_music.silent) Native.call('musicPlay', !widget.active.isPaused);
  }

  @override
  void dispose() {
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    Native.call('keepOn', false);
    if (!_music.silent) Native.call('musicClose');
    super.dispose();
  }

  /// The drill as it is now. [widget] can be older: nothing on screen is rebuilt while another app shows.
  ActiveSession get _live {
    final a = _store.s.active;
    return a != null && a.startedAt == widget.active.startedAt ? a : widget.active;
  }

  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed && _away) {
      _away = false;
      LiveScene.back();
      _last = Clock.ms();
      _run();
    }
    // Another app (or a call) taking over stops the drill and its music at once; turning the screen off does not.
    if (state == AppLifecycleState.paused && !_away && !_done && await Native.call<bool>('screenOn') != false && mounted) _leave();
  }

  /// Everything is told directly, because no frame is drawn in the background that would carry the news.
  void _leave() {
    _away = true;
    _tick?.cancel();
    if (!_music.silent) Native.call('musicPlay', false);
    LiveScene.hold();
    if (_closingAt > 0) {   // it was already ending by the user's own choice
      _done = true;
      widget.onComplete(_closingSec);
    } else if (!_live.isPaused) {
      widget.onPause();
    }
  }

  int get _left => math.max(0, _total * 1000 - _live.elapsedMs(_now));
  double get _endK => math.min(_closingAt > 0 ? 1 - ((_now - _closingAt) / _manualMs).clamp(0.0, 1.0) : 1.0, (_left / _fadeMs).clamp(0.0, 1.0));

  void _run() {
    if (!mounted || _away) return;
    if (!_done && _store.s.active?.startedAt != widget.active.startedAt) {   // ended from outside (paused too long, or another drill began)
      if (!_music.silent) Native.call('musicPlay', false);
      return;
    }
    final now = Clock.ms(), dt = (now - _last).clamp(0, 1000) / 1000;
    _last = now;
    setState(() => _now = now);
    if (!_music.silent) {
      if (!_live.isPaused) _fadeIn = math.min(1, _fadeIn + dt / 3);
      _userLevel = _muted ? math.max(0, _userLevel - dt / .6) : math.min(1, _userLevel + dt / 3);
      final level = _userLevel * _fadeIn * _endK * _endK;
      if ((level - _sent).abs() > .004) Native.call('musicLevel', _sent = level);
    }
    if (!_done && _closingAt > 0 && now - _closingAt > _manualMs + 60) {
      _done = true;
      widget.onComplete(_closingSec);
      return;
    }
    if (!_done && _closingAt == 0 && _left == 0) {
      _done = true;
      widget.onComplete(_total);
      return;
    }
    final moving = _closingAt > 0 || _left < _fadeMs + 1000;
    final fading = !_music.silent && !_live.isPaused && (_fadeIn < 1 || (_muted ? _userLevel > 0 : _userLevel < 1));
    _tick = Timer(Duration(milliseconds: moving ? 33 : fading ? 100 : 250), _run);
  }

  Future<void> _end() async {
    final d = widget.d, sec = _live.elapsedMs(Clock.ms()) ~/ 1000, min = sec ~/ 60, reached = sec >= d.completeAfterSec;
    final pct = (sec * 100 ~/ _total).clamp(0, 100), need = (d.completeAfterSec + 59) ~/ 60;
    final body = reached ? "You've given $pct% of the time. It will be marked complete."
        : min >= 1 ? 'Your $min ${min == 1 ? 'minute still counts' : 'minutes still count'}. Stay $need min in total (80%) to mark it complete.' : 'It will stay on your day for later.';
    final end = await showDialog<bool>(context: context, builder: (x) => AlertDialog(title: T(reached ? 'Complete this drill?' : 'End this drill?', Ty.titleLg, x.c.ink), content: T(body, Ty.body, x.c.inkMuted),
        actions: [SButton(reached ? 'Complete' : 'End drill', () => Navigator.pop(x, true), kind: Btn.outlined, compact: true), SButton('Keep going', () => Navigator.pop(x), compact: true)]));
    if (end != true || !mounted || _done) return;
    if (reached) {
      _closingSec = sec;
      _closingAt = Clock.ms();
      _tick?.cancel();
      _run();
    } else {
      _done = true;
      _tick?.cancel();
      sec >= 60 ? widget.onPartial(sec) : widget.onAbandon();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, d = widget.d, paused = _live.isPaused, k = _endK, left = (_left + 999) ~/ 1000;
    final veil = math.max(1 - (_left / 2600).clamp(0.0, 1.0), _closingAt > 0 ? 1 - k : 0.0);
    final invite = _closingAt > 0 ? 1.0 : (1 - (_left - 2000) / (_fadeMs * .6)).clamp(0.0, 1.0);
    final shade = Colors.black;
    return PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) _end(); }, child: Stack(fit: StackFit.expand, children: [
      LiveScene(sceneOf(d.theme), playing: !paused, still: !widget.animate, showPoster: false, timeMs: () => _live.elapsedMs(Clock.ms())),
      DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .18, .72, 1],
          colors: [shade.withValues(alpha: .35), Colors.transparent, Colors.transparent, shade.withValues(alpha: .5)]))),
      Opacity(opacity: .15 + .85 * k, child: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 32), child: Column(children: [
        Row(children: [
          Expanded(child: Eyebrow(d.name, color: Palette.veilMuted)),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: shade.withValues(alpha: .35), borderRadius: BorderRadius.circular(20)), child: Row(children: [
            if (paused) Icon(Icons.pause_rounded, size: 14, color: c.gold) else Container(width: 11, height: 11, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 1.6, color: const Color(0xFFE7C27C)))),
            gapW(6), T(paused ? 'Paused · ${mmss(left)}' : mmss(left), Ty.label.copyWith(fontFeatures: const [FontFeature.tabularFigures()]), Palette.veilInk)])),
        ]),
        const Spacer(),
        if (invite > 0 && !paused) Opacity(opacity: invite, child: Padding(padding: const EdgeInsets.only(bottom: 16), child: T(_endLine, Ty.affirmation, Palette.veilInk, align: TextAlign.center, raw: true))),
        if (d.message.trim().isNotEmpty) T(d.message, Ty.affirmation, Palette.veilInk, align: TextAlign.center),
        gapH(24),
        Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 20, children: [
          if (!_music.silent) _Round(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, _muted ? 'Unmute music' : 'Mute music', () => setState(() => _muted = !_muted)),
          _Round(paused ? Icons.play_arrow_rounded : Icons.pause_rounded, paused ? 'Resume' : 'Pause', paused ? widget.onResume : widget.onPause),
          _Round(Icons.stop_rounded, 'End drill', _end),
        ]),
      ])))),
      // The soft dim into the completion screen's page colour, so the next screen simply appears out of it.
      if (veil > 0) IgnorePointer(child: ColoredBox(color: c.canvas.withValues(alpha: veil))),
    ]));
  }
}

class _Round extends StatelessWidget {
  const _Round(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tap(radius: 28, label: label, border: Border.all(width: 1.5, color: Palette.veilInk.withValues(alpha: .8)), onTap: onTap,
      child: SizedBox.square(dimension: 56, child: Icon(icon, color: Palette.veilInk)));
}

// ---------- complete ----------

class CompleteScreen extends StatefulWidget {
  const CompleteScreen(this.d, {super.key, required this.onBack, required this.onJourney});
  final Drill d;
  final VoidCallback onBack, onJourney;
  @override
  State<CompleteScreen> createState() => _CompleteScreenState();
}

class _CompleteScreenState extends State<CompleteScreen> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1550))..forward();
  // A different Murli point after each drill.
  late final _point = Content.forCompletion(context.readStore.s.completions.length);
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ColoredBox(color: c.canvas, child: FadeTransition(opacity: CurvedAnimation(parent: _a, curve: const Interval(0, .58)), child: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: LayoutBuilder(builder: (_, box) => SingleChildScrollView(child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight), child: IntrinsicHeight(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Spacer(),
          Center(child: AnimatedBuilder(animation: _a, builder: (_, _) => CustomPaint(size: const Size(230, 155),
              painter: LotusPainter(c.gold, c.dark ? const Color(0xFFFFF4D8) : c.gold, const Interval(.1, 1, curve: Curves.easeOutCubic).transform(_a.value))))),
          gapH(18), Eyebrow('${widget.d.name} · ${widget.d.duration} min', color: c.goldInk, align: TextAlign.center), gapH(6),
          T('Drill complete', Ty.displayLg, c.ink, align: TextAlign.center), gapH(24),
          if (_point != null) PointCard(_point.text, 'Murli point'),
          const Spacer(), gapH(16),
          SButton('Back to my day', widget.onBack, large: true), gapH(4),
          SButton('See my journey', widget.onJourney, kind: Btn.text, icon: Icons.insights_outlined),
        ])))))))));
  }
}
