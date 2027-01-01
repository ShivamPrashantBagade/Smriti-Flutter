import 'package:flutter/services.dart';

/// Everything the screens ask of the phone, over the one channel "smriti/native" (Kotlin: ui/Bridge.kt, Swift: Bridge.swift).
class Native {
  static const _ch = MethodChannel('smriti/native');
  static final _on = <String, List<void Function(dynamic)>>{};

  static void init() => _ch.setMethodCallHandler((c) async {
        for (final f in [...?_on[c.method]]) {
          f(c.arguments);
        }
      });

  static void Function() on(String event, void Function(dynamic) f) {
    (_on[event] ??= []).add(f);
    return () => _on[event]?.remove(f);
  }

  /// Stops everything being tried out (music, bells, notification sounds) and lets its buttons know.
  static void quiet() {
    for (final (stop, kind) in const [('previewStop', 'preview'), ('bellStop', 'bell'), ('notifStop', 'notif')]) {
      call(stop);
      for (final f in [...?_on['audioEnded']]) {
        f(kind);
      }
    }
  }

  static Future<T?> call<T>(String m, [Object? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static bool hapticsOn = true;
  static void tick() => _haptic('tick');
  static void click() => _haptic('click');
  static void _haptic(String k) {
    if (hapticsOn) call('haptic', k);
  }
}

class Perms {
  const Perms({this.notifications = true, this.exactAlarms = true, this.fullScreen = true, this.battery = true, this.directLaunch = true});
  factory Perms.from(Map? m) => Perms(notifications: m?['notifications'] ?? true, exactAlarms: m?['exactAlarms'] ?? true,
      fullScreen: m?['fullScreen'] ?? true, battery: m?['battery'] ?? true, directLaunch: m?['directLaunch'] ?? true);
  final bool notifications, exactAlarms, fullScreen, battery, directLaunch;
  bool get anyBlocked => !notifications || !exactAlarms;
  @override
  bool operator ==(Object other) => other is Perms && other.notifications == notifications && other.exactAlarms == exactAlarms &&
      other.fullScreen == fullScreen && other.battery == battery && other.directLaunch == directLaunch;
  @override
  int get hashCode => Object.hash(notifications, exactAlarms, fullScreen, battery, directLaunch);
}
