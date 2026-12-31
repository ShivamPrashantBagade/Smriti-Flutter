import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/media.dart';

/// Scenes whose live picture gave up on this phone since the app opened: they use still pictures from then on.
final _stillOnly = <String>{};

/// A scene drawn live by its own code, in the phone's web view. Until its first frame the poster shows, or black when
/// [showPoster] is false. When the live picture can't go on, still pictures follow the drill's time ([timeMs]) instead.
class LiveScene extends StatefulWidget {
  const LiveScene(this.scene, {super.key, this.playing = true, this.still = false, this.showPoster = true, this.timeMs});
  final Scene scene;
  final bool playing, still, showPoster;
  final int Function()? timeMs;

  /// Screenshots and tests have no web view: they show the poster.
  static bool posterOnly = false;
  @override
  State<LiveScene> createState() => _LiveSceneState();
}

class _LiveSceneState extends State<LiveScene> {
  MethodChannel? _ch;
  bool _ready = false, _gone = false, _late = false;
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
    // A drill opens from black into the scene's first frame. When that takes long, its still picture comes in meanwhile.
    if (!widget.showPoster) _wait = Timer(const Duration(seconds: 2), () => setState(() => _late = true));
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _created(int id) {
    _ch = MethodChannel('smriti/scene/$id')
      ..setMethodCallHandler((c) async {
        if (!mounted) return;
        _wait?.cancel();
        debugPrint('scene ${widget.scene.key}: ${c.method} after ${_since.elapsedMilliseconds} ms');
        if (c.method == 'ready') setState(() => _ready = true);
        if (c.method == 'fail') setState(() => _stillOnly.add(widget.scene.key));
      });
    _ch!.invokeMethod('playing', widget.playing).catchError((_) => null);
  }

  @override
  void didUpdateWidget(LiveScene old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing) _ch?.invokeMethod('playing', widget.playing).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scene;
    if (LiveScene.posterOnly) return SizedBox.expand(child: Image.asset(s.poster, fit: BoxFit.cover));
    if (_stillOnly.contains(s.key)) return SceneStills(s, widget.timeMs);
    final args = {'id': s.key, 'still': widget.still, 'playing': widget.playing};
    const codec = StandardMessageCodec();
    return ColoredBox(color: Colors.black, child: Stack(fit: StackFit.expand, children: [
      if (defaultTargetPlatform == TargetPlatform.iOS)
        UiKitView(viewType: 'smriti/scene', creationParams: args, creationParamsCodec: codec, onPlatformViewCreated: _created, hitTestBehavior: PlatformViewHitTestBehavior.transparent)
      else
        AndroidView(viewType: 'smriti/scene', creationParams: args, creationParamsCodec: codec, onPlatformViewCreated: _created, hitTestBehavior: PlatformViewHitTestBehavior.transparent),
      if (!_gone)
        IgnorePointer(child: AnimatedOpacity(opacity: _ready ? 0 : 1, duration: Duration(milliseconds: widget.showPoster || _late ? 500 : 250), onEnd: () => setState(() => _gone = _ready),
            child: widget.showPoster ? Image.asset(s.poster, fit: BoxFit.cover)
                : ColoredBox(color: Colors.black, child: AnimatedOpacity(opacity: _late ? 1 : 0, duration: const Duration(milliseconds: 700),
                    child: Image(image: _still, fit: BoxFit.cover, gaplessPlayback: true))))),
    ]));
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
