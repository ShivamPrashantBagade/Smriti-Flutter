import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../data/catalogue.dart';
import '../data/time.dart';
import 'i18n.dart';
import 'native.dart';

class Teaching {
  Teaching(Map<String, dynamic> o) : id = o['id'], source = o['source'] ?? '', _t = o;
  final String id, source;
  final Map<String, dynamic> _t;
  String get hi => _t['hi'] ?? '';
  String get en => _t['en'] ?? '';
  String get text {
    final t = _t[I18n.lang] as String? ?? '';
    return t.trim().isEmpty ? hi : t;
  }
}

/// The app's shipped words: teachings, bell and closing lines, golden-card texts, and the Discover catalogue.
class Content {
  static List<Teaching> teachings = [];
  static String teachingLabel = 'भावार्थ';
  static List<Map<String, dynamic>> golden = [];
  static List<Map<String, dynamic>> _bell = [], _end = [];
  static Map<String, CatalogueDrill> drills = {};
  static List<Collection> collections = [];

  static Future<void> load(AssetBundle b) async {
    Future<dynamic> j(String p) async => jsonDecode(await b.loadString('assets/$p'));
    List<Map<String, dynamic>> maps(dynamic l) => [for (final o in l) (o as Map).cast<String, dynamic>()];
    final t = await j('widget/drill_points_hi.json');
    teachingLabel = t['label'] ?? teachingLabel;
    teachings = [for (final o in maps(t['points'])) Teaching(o)];
    golden = maps(await j('today/golden_card_text.json'));
    _bell = maps(await j('messages/bell.json'));
    _end = maps(await j('messages/end_drill.json'));
    final c = await j('discover/drills.json');
    drills = {for (final o in maps(c['drills'])) o['id'] as String: CatalogueDrill.fromJson(o)};
    collections = [for (final o in maps(c['collections'])) Collection.fromJson(o, drills)];
  }

  static int get latestRelease => drills.values.fold(0, (m, d) => max(m, d.release));

  static Teaching? forHour(DateTime now) =>
      teachings.isEmpty ? null : teachings[(now.millisecondsSinceEpoch + now.timeZoneOffset.inMilliseconds) ~/ 3600000 % teachings.length];
  static Teaching? forDay(DateTime day) => teachings.isEmpty ? null : teachings[epochDay(day) % teachings.length];
  static Teaching? forCompletion(int n) => teachings.isEmpty ? null : teachings[(n + teachings.length ~/ 2) % teachings.length];

  static String _line(Map<String, dynamic> m) => (m[I18n.lang] ?? m['hi'] ?? '') as String;
  static String bellLine(int slot) => _bell.isEmpty ? 'मैं शान्त आत्मा हूँ' : _line(_bell[slot ~/ 5 * 7 % _bell.length]);

  /// The closing line of a drill: a shuffled cycle, every line once before any repeats.
  static Future<String> nextEndLine() async {
    if (_end.isEmpty) return 'Gently, come back to the room…';
    final saved = (await Native.call<String>('kvGet', 'endCycle')) ?? '';
    var order = [for (final x in saved.split(',')) int.tryParse(x)].whereType<int>().where((i) => i < _end.length).toList();
    if (order.isEmpty) order = List.generate(_end.length, (i) => i)..shuffle();
    final i = order.removeAt(0);
    Native.call('kvSet', {'k': 'endCycle', 'v': order.join(',')});
    return _line(_end[i]);
  }
}
