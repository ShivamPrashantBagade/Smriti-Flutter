/// What plays when a drill begins. Scenes are drawn live by their own code (assets/live/scenes/<key>.html).
class Scene {
  const Scene(this.key, this.label, this.description, {this.focus = 0, this.stills = const [], this.loopSec = 60});
  final String key, label, description;

  /// Where a wide crop sits on the tall poster: -1 top, 0 middle, 1 bottom.
  final double focus;

  /// (second, picture) of each swaroop, shown when the live picture can't run.
  final List<(int, String)> stills;
  final int loopSec;
  String get poster => 'assets/posters/$key.webp';
}

const scenes = [
  Scene('panch', 'Panch Swarup 1', 'Five living paintings: Paramdham, Lakshmi-Narayan, Ganesha, meditation and the angel of light', focus: -0.35, loopSec: 300,
      stills: [(0, 'lightbody'), (60, 'panch_lakshmi'), (105, 'panch_satyug'), (120, 'panch_ganesha'), (180, 'panch_ripples'), (240, 'panch_angel')]),
  Scene('panch2', 'Panch Swarup 2', 'Five living paintings: Paramdham, Lakshmi-Narayan, Shiva Puja, meditation and the angel of light', focus: -0.2, loopSec: 300,
      stills: [(0, 'lightbody'), (60, 'panch2_lakshmi'), (120, 'panch2_shiva'), (180, 'panch2_light'), (240, 'panch2_angel')]),
  Scene('supremesoul', 'Soul Consciousness', 'The Supreme point of light, breathing on a saffron glow', stills: [(0, 'supremesoul')]),
  Scene('paramdham', 'Paramdham Meditation', 'Souls receiving power from the Supreme', focus: -0.25, stills: [(0, 'lightbody')]),
  Scene('3swaroop', '3 Swarup', 'Paramdham, Lakshmi-Narayan and the angel of light, a minute each', focus: -0.45, loopSec: 180,
      stills: [(0, 'lightbody'), (60, 'panch2_lakshmi'), (120, 'panch2_angel')]),
  Scene('sakash', 'Sakash', 'Rays from the Supreme onto the turning Earth', focus: 0.35, stills: [(0, 'sakash')]),
  Scene('farishta', 'Farishta Brahma Drishti', 'The point of light above Brahma Baba, ripples of light and a glowing aura', focus: -0.1, stills: [(0, 'farishta')]),
];

const _sceneAliases = {'video-paramdham': 'supremesoul', 'video-sakaash': 'sakash', 'video-angel-light': '3swaroop', 'video-angel-peace': '3swaroop',
  '3swarupdrill': '3swaroop', 'farishta1': '3swaroop', 'farishta2': '3swaroop', 'lakshminarayan': '3swaroop', 'sakaash': 'sakash',
  'tree': 'supremesoul', 'candle': 'supremesoul', 'night-sky': 'supremesoul', 'calm-water': 'supremesoul', 'lotus': 'supremesoul',
  'sunrise': 'supremesoul', 'divine-light': 'supremesoul', 'nightlake': 'supremesoul'};

Scene sceneOf(String? key) {
  final k = _sceneAliases[key] ?? key;
  return scenes.firstWhere((s) => s.key == k, orElse: () => scenes.first);
}

/// The still for second [sec] of a scene.
String stillAt(Scene s, int sec) {
  final t = sec % s.loopSec;
  var name = s.stills.first.$2;
  for (final (from, p) in s.stills) {
    if (from <= t) name = p;
  }
  return 'assets/live/stills/$name.webp';
}

class MusicTrack {
  const MusicTrack(this.key, this.label, this.description);
  final String key, label, description;
  bool get silent => key == 'none';
}

const musicTracks = [
  MusicTrack('none', 'No music', 'Silence'),
  MusicTrack('light_within', 'Light Within', '6 min, loops'),
  MusicTrack('limitless_peace', 'Limitless Peace', '6 min, loops'),
  MusicTrack('heavenly_choir_piano', 'Heavenly Choir & Piano', '2 min, loops'),
  MusicTrack('infinite_love', 'Infinite Love', '4 min, loops'),
  MusicTrack('still_water_temple', 'Still Water Temple', '5½ min, loops'),
];
const _musicAliases = {'music_1': 'still_water_temple', 'music_2': 'limitless_peace', 'music_3': 'infinite_love', 'drone': 'infinite_love'};
MusicTrack musicOf(String? key) {
  final k = _musicAliases[key] ?? key;
  return musicTracks.firstWhere((t) => t.key == k, orElse: () => musicTracks.first);
}

class BellSound {
  const BellSound(this.key, this.label, this.description, this.lengthMs);
  final String key, label, description;
  final int lengthMs;
}

const bellSounds = [
  BellSound('bell1', 'Default bell', 'Clear and bright', 8000),
  BellSound('default', 'Bell 1', 'Soft and clear · the SMRITI bell', 12167),
  BellSound('bell2', 'Bell 2', 'Warm and mellow', 8000),
  BellSound('bell3', 'Bell 3', 'Deep and resonant', 8000),
  BellSound('bell4', 'Bell 4', 'Deep, with a long hum', 10000),
  BellSound('bell5', 'Bell 5', 'High and sparkling', 10000),
  BellSound('bell6', 'Bell 6', 'Clear temple bell', 10000),
  BellSound('bell7', 'Bell 7', 'Light and bright', 10000),
  BellSound('bell8', 'Bell 8', 'Bright and ringing', 10000),
  BellSound('bell9', 'Bell 9', 'Warm, with a long glow', 13125),
];
BellSound bellOf(String? key) => bellSounds.firstWhere((b) => b.key == key, orElse: () => bellSounds.first);

/// Key, label and description of the drill reminder sounds.
const notifSounds = [
  ('ns1', 'Notification sound 1', '3 sec · WAV, full quality'),
  ('ns2', 'Notification sound 2', '3 sec · WAV, full quality'),
  ('ns3', 'Notification sound 3', '3 sec · WAV, full quality'),
];
String notifLabel(String key) => notifSounds.firstWhere((s) => s.$1 == key, orElse: () => notifSounds.first).$2;

/// The home header pictures: a new one each day, in this order.
const headers = ['home_header', 'home_header_lotus', 'home_header_lotus_night', 'home_header_mountain', 'home_header_diya',
  'home_header_earth', 'home_header_boat', 'home_header_path'];
