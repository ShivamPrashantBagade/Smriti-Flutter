import 'dart:math';

import 'models.dart';

/// A drill offered in Discover (assets/discover/drills.json, shipped with each app update).
class CatalogueDrill {
  CatalogueDrill.fromJson(Map<String, dynamic> o)
      : id = o['id'], name = o['name'], hindi = o['hi'] ?? '', scene = o['scene'], minutes = o['minutes'], music = o['music'] ?? 'none',
        time = o['time'] ?? 'anytime', line = o['line'] ?? '', release = o['release'] ?? 1, atMinute = _at(o['at']),
        category = _cat(o['category'], o['scene']), look = o['look'] ?? '', source = o['from'] ?? '',
        steps = [for (final s in (o['steps'] as List? ?? const [])) s as String];
  final String id, name, hindi, scene, music, time, line, look, source;
  final int minutes, release;
  final int? atMinute;
  final Category category;
  final List<String> steps;

  static int? _at(String? a) {
    if (a == null || !a.contains(':')) return null;
    final p = a.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }
  static Category _cat(String? c, String scene) => Category.values.firstWhere((x) => x.name == c?.toUpperCase(),
      orElse: () => scene == 'sakash' ? Category.SAKAASH : Category.MEDITATION);

  /// The drill as it goes into My drills: not scheduled until the user picks a time.
  Drill toDrill([String? id]) => Drill(id: id ?? newId(), name: name,
      minute: atMinute ?? switch (time) { 'morning' => 390, 'evening' => 1140, _ => 780 },
      duration: minutes, category: category, theme: scene, music: music, scheduled: false, source: this.id, line: line, tod: time);
}

/// A shelf in Discover: a named set of drills.
class Collection {
  Collection.fromJson(Map<String, dynamic> o, Map<String, CatalogueDrill> all)
      : id = o['id'], name = o['name'], hindi = o['hi'], short = o['short'], about = o['about'], isNew = o['new'] ?? false,
        note = o['note'] ?? '', more = {for (final e in ((o['also'] as Map?) ?? const {}).entries) e.key as String: [for (final x in e.value) x as String]},
        drills = [for (final d in o['drills']) all[d]!];
  final String id, name, hindi, short, about, note;
  final bool isNew;
  final List<CatalogueDrill> drills;

  /// Other catalogue ids that are the same drill at another time of day.
  final Map<String, List<String>> more;
  int get minutes => drills.fold(0, (n, d) => n + d.minutes);

  /// The user's own drills that came from [d] (or from its twin at another time).
  List<Drill> mine(AppState s, CatalogueDrill d) {
    final ids = {d.id, ...?more[d.id]};
    return [for (final x in s.drills) if (ids.contains(x.source)) x]..sort((a, b) => a.minute.compareTo(b.minute));
  }
}

const tryPrefix = 'try:';
String newId() {
  final r = Random.secure();
  String h(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${h(8)}-${h(4)}-4${h(3)}-a${h(3)}-${h(12)}';
}

/// The eight starter drills (also Settings › Restore starter drills).
List<Drill> starterDrills() {
  Drill d(String id, String name, int h, int len, Category c, String theme, String music, String line) =>
      Drill(id: id, name: name, minute: h * 60 + 15, duration: len, category: c, theme: theme, music: music, line: line, source: id);
  const five = 'Five forms of the soul, one after another', soul = 'See yourself as a soul, a point of light', three = 'Soul, angel and deity, a minute each';
  return [
    d('seed-panch-am', 'Panch Swarup Drill', 11, 5, Category.SWAROOP, 'panch', 'light_within', five),
    d('seed-soul-noon', 'Soul Consciousness Drill', 12, 3, Category.MEDITATION, 'supremesoul', 'limitless_peace', soul),
    d('seed-paramdham', 'Paramdham Meditation Drill', 13, 3, Category.MEDITATION, 'paramdham', 'heavenly_choir_piano', 'Rest as a soul in the home of light'),
    d('seed-3swarup-pm', '3 Swarup Drill', 15, 3, Category.SWAROOP, '3swaroop', 'infinite_love', three),
    d('seed-panch-pm', 'Panch Swarup Drill', 16, 5, Category.SWAROOP, 'panch2', 'still_water_temple', five),
    d('seed-soul-eve', 'Soul Consciousness Drill', 17, 3, Category.MEDITATION, 'supremesoul', 'heavenly_choir_piano', soul),
    d('seed-sakash', 'Sakash Drill', 18, 4, Category.SAKAASH, 'sakash', 'infinite_love', 'Give rays of peace to the whole world'),
    d('seed-3swarup-night', '3 Swarup Drill', 21, 3, Category.SWAROOP, '3swaroop', 'limitless_peace', three),
  ];
}
