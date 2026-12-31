import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/native.dart';
import 'core/store.dart';
import 'ui/drill.dart';
import 'ui/scene.dart';

Future<void> _start(Widget Function(Store) app) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Errors in the app's own code go into the crash report that the user can choose to send.
  final show = FlutterError.onError;
  FlutterError.onError = (d) {
    show?.call(d);
    Native.call('dartError', '${d.exceptionAsString()}\n${d.stack}');
  };
  WidgetsBinding.instance.platformDispatcher.onError = (e, st) {
    Native.call('dartError', '$e\n$st');
    return true;
  };
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final store = Store();
  await store.load(rootBundle);
  runApp(app(store));
}

void main() => _start((s) => SmritiApp(s));

/// Android: the drill moment (reminder, session, completion) in a screen of its own, over the lock screen.
@pragma('vm:entry-point')
void drillMain() {
  LiveScene.stage = true;
  _start((s) => SmritiApp(s, home: const DrillHost()));
}
