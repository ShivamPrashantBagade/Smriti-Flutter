import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/media.dart';

/// A scene drawn live by its own code, in the phone's web view. Until its first frame the poster shows, or black when
/// [showPoster] is false. When the live picture can't go on, still pictures follow the drill's time ([timeMs]) instead.
///
/// In an Android drill ([stage]) the scene is not part of the Flutter picture at all: it lies underneath, straight on the
/// phone's screen, and this widget leaves its place see-through. That way no frame of it passes through Flutter.
class LiveScene extends StatefulWidget {
  const LiveScene(this.scene, {super.key, this.playing = true, this.still = false, this.showPoster = true, this.timeMs});
  final Scene scene;
  final bool playing, still, showPoster;
  final int Function()? timeMs;

  /// Screenshots and tests have no web view: they show the poster.
  static bool posterOnly = false;

  /// The app has just left the screen: every live picture stops at once, without waiting for a frame. Its still picture
  /// covers it from now on, because the phone may throw away what a hidden picture had drawn.
  static void hold() {
    for (final s in _LiveSceneState._all) {
      s._tell('playing', {'on': false});
      s._hold();
    }
  }

  /// The app is back: the live picture is loaded afresh behind the still one, which stays until the drill goes on.
  static void back() {
    for (final s in _LiveSceneState._all) {
      if (s._covered) s._tell('again');
    }
  }

  /// This engine draws the Android drill screen, above the scene's own layer.
  static bool stage = false;
  @override
  State<LiveScene> createState() => _LiveSceneState();
}

class _LiveSceneState extends State<LiveScene> {
  static const _stage = MethodChannel('smriti/stage');
  static final _onStage = <int, _LiveSceneState>{};
  static int _tokens = 0;
  static final _all = <_LiveSceneState>{};

  MethodChannel? _ch;
  int _token = -1;
  bool _ready = false, _gone = false, _late = false, _failed = false, _again = false, _covered = false;
  final _since = Stopwatch()..start();
  Timer? _wait;

  AssetImage get _still => AssetImage(stillAt(widget.scene, (widget.timeMs?.call() ?? 0) ~/ 1000));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read now, before the live picture keeps the phone busy.
    if (!widget.showPoster && !LiveScene.posterOnly) precacheImage(_still, context);
  }

  @override
  void initState() {
    super.initState();
    _all.add(this);
    // A drill opens from black into the scene's first frame. When that takes long, its still picture comes in meanwhile.
    if (!widget.showPoster) _wait = Timer(const Duration(seconds: 2), () => setState(() => _late = true));
    if (!LiveScene.stage || LiveScene.posterOnly) return;
    _onStage[_token = _tokens++] = this;
    _stage.setMethodCallHandler((c) async => _onStage[c.arguments]?._event(c.method));
    _tell('show', {'id': widget.scene.key, 'still': widget.still, 'playing': widget.playing});
  }

  @override
  void dispose() {
    _all.remove(this);
    _wait?.cancel();
    if (_onStage.remove(_token) != null) _tell('hide');
    super.dispose();
  }

  void _hold() => setState(() { _covered = _late = true; _gone = false; });

  Future<void> _tell(String what, [Map<String, Object?> more = const {}]) async {
    try {
      await (LiveScene.stage ? _stage.invokeMethod(what, {'token': _token, ...more}) : _ch?.invokeMethod(what, more.values.firstOrNull));
    } on MissingPluginException {
      // the scene has just been closed
    } on PlatformException {
      // the scene has just been closed
    }
  }

  void _event(String e) {
    if (!mounted) return;
    debugPrint('scene ${widget.scene.key}: $e after ${_since.elapsedMilliseconds} ms');
    switch (e) {
      case 'ready':
        _wait?.cancel();
        // Loaded again: it goes on from the moment the drill has reached.
        if (_again) _tell('seek', {'ms': widget.timeMs?.call() ?? 0});
        setState(() { _ready = true; _again = false; });
      case 'reload':
        setState(() { _ready = _gone = false; _late = _again = true; });
      case 'fail':
        _wait?.cancel();
        setState(() => _failed = true);
    }
  }

  void _created(int id) {
    _ch = MethodChannel('smriti/scene/$id')..setMethodCallHandler((c) async => _event(c.method));
    _tell('playing', {'on': widget.playing});
  }

  @override
  void didUpdateWidget(LiveScene old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing) _tell('playing', {'on': widget.playing});
    if (widget.playing && !old.playing && _covered) {
      _covered = false;
      if (_ready) _tell('seek', {'ms': widget.timeMs?.call() ?? 0});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scene;
    if (LiveScene.posterOnly) return SizedBox.expand(child: Image.asset(s.poster, fit: BoxFit.cover));
    if (_failed) return SceneStills(s, widget.timeMs);
    final args = {'id': s.key, 'still': widget.still, 'playing': widget.playing};
    const codec = StandardMessageCodec();
    final layers = Stack(fit: StackFit.expand, children: [
      if (LiveScene.stage) const SizedBox.expand()
      else if (defaultTargetPlatform == TargetPlatform.iOS)
        UiKitView(viewType: 'smriti/scene', creationParams: args, creationParamsCodec: codec, onPlatformViewCreated: _created, hitTestBehavior: PlatformViewHitTestBehavior.transparent)
      else
        AndroidView(viewType: 'smriti/scene', creationParams: args, creationParamsCodec: codec, onPlatformViewCreated: _created, hitTestBehavior: PlatformViewHitTestBehavior.transparent),
      if (!_gone)
        IgnorePointer(child: AnimatedOpacity(opacity: _ready && !_covered ? 0 : 1, duration: Duration(milliseconds: widget.showPoster || _late ? 500 : 250), onEnd: () => setState(() => _gone = _ready && !_covered),
            child: widget.showPoster ? Image.asset(s.poster, fit: BoxFit.cover)
                : ColoredBox(color: Colors.black, child: AnimatedOpacity(opacity: _late ? 1 : 0, duration: const Duration(milliseconds: 700),
                    child: Image(image: _still, fit: BoxFit.cover, gaplessPlayback: true))))),
    ]);
    return LiveScene.stage ? layers : ColoredBox(color: Colors.black, child: layers);
  }
}

/// The scene's still pictures, one per swaroop, crossfading in step with the drill's time.
class SceneStills extends StatefulWidget {
  const SceneStills(this.scene, this.timeMs, {super.key});
  final Scene scene;
  final int Function()? timeMs;
  @override
  State<SceneStills> createState() => _SceneStillsState();
}

class _SceneStillsState extends State<SceneStills> {
  final _opened = Stopwatch()..start();
  late final Timer _t;
  int _sec(int ahead) => (widget.timeMs?.call() ?? _opened.elapsedMilliseconds) ~/ 1000 + ahead;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      precacheImage(AssetImage(stillAt(widget.scene, _sec(5))), context);
      setState(() {});
    });
  }
  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final a = stillAt(widget.scene, _sec(0));
    return ColoredBox(color: Colors.black, child: AnimatedSwitcher(duration: const Duration(milliseconds: 1200),
        child: SizedBox.expand(key: ValueKey(a), child: Image.asset(a, fit: BoxFit.cover, gaplessPlayback: true))));
  }
}
