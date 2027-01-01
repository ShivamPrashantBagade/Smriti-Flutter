// Draws every screen with sample data into build/screens (kept by CI), and fails when one of them throws or overflows.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/app.dart';
import 'package:smriti/core/content.dart';
import 'package:smriti/core/store.dart';
import 'package:smriti/data/catalogue.dart';
import 'package:smriti/data/history.dart';
import 'package:smriti/data/media.dart';
import 'package:smriti/data/models.dart';
import 'package:smriti/data/time.dart';
import 'package:smriti/ui/drill.dart';
import 'package:smriti/ui/drills.dart';
import 'package:smriti/ui/journey.dart';
import 'package:smriti/ui/onboarding.dart';
import 'package:smriti/ui/scene.dart';
import 'package:smriti/ui/settings.dart';
import 'package:smriti/ui/share.dart';
import 'package:smriti/ui/teaching.dart';
import 'package:smriti/ui/today.dart';

final now = DateTime(2026, 12, 30, 12, 40), today = dayOf(now);
final calls = <String>[], full = <MethodCall>[];
late Store store;

AppState sample({bool all = false, Prefs? prefs}) {
  final d = starterDrills();
  final done = all ? d : d.take(2);
  return AppState(drills: d, prefs: prefs ?? const Prefs(onboarded: true, appearance: Appearance.DARK), journeyStart: plusDays(today, -40), discoverSeen: 99,
      celebrated: iso(today), goldDay: all ? iso(today) : '', goldCount: all ? 1 : 0, archivedCount: 150, archivedSeconds: 30000, bells: const BellPrefs(enabled: true),
      completions: [for (final x in done) Completion(x.id, today, x.duration * 60, now.millisecondsSinceEpoch)]);
}

String history() => historyToJson({for (var i = 1; i <= 40; i++) plusDays(today, -i): DaySummary(plusDays(today, -i), 8, i % 5 == 3 ? 5 : i % 11 == 4 ? 0 : 8, (i % 5 == 3 ? 14 : i % 11 == 4 ? 0 : 29) * 60,
    [for (final (k, d) in starterDrills().indexed) DayDrill(d.name, d.minute, d.duration, i % 5 != 3 || k < 5, d.theme)])});

Future<void> shot(WidgetTester t, String name, AppState s, {Widget? home, Widget? page, int tab = 0, bool ios = false, Future<void> Function(WidgetTester)? then, double scroll = 0, Size size = const Size(393, 852)}) async {
  debugDisableShadows = false;
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 80, bottom: 48);
  addTearDown(t.view.reset);
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('smriti/native'), (c) async {
    calls.add(c.method);
    full.add(c);
    return switch (c.method) {
      'load' => {'platform': ios ? 'ios' : 'android', 'state': jsonEncode(s.toJson()), 'history': history(), 'installed': iso(plusDays(today, -40)), 'version': '5.0.0', 'maker': 'Samsung',
        'tips': ['Settings › Battery › Background usage limits', 'Add SMRITI to "Never sleeping apps"', 'Set battery use to Unrestricted'], 'perms': {'notifications': true, 'exactAlarms': true, 'fullScreen': true, 'battery': false, 'directLaunch': true}},
      'perms' => {'notifications': true, 'exactAlarms': true, 'fullScreen': true, 'battery': false, 'directLaunch': true},
      'pending' => <Object>[], 'health' => 'Notifications: on\nExact alarms: on', 'reminderLog' => '', _ => null };
  });
  await t.runAsync(() async => (store = Store()).load(rootBundle));
  final key = GlobalKey();
  final root = home ?? (page != null ? Shell(page) : Home(tab: tab));
  await t.pumpWidget(RepaintBoundary(key: key, child: SmritiApp(store, home: root)));
  Future<void> settle() async {
    await t.runAsync(() async {
      for (final e in find.byType(Image, skipOffstage: false).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
      for (final e in find.byType(Container, skipOffstage: false).evaluate()) {
        final d = (e.widget as Container).decoration;
        if (d is BoxDecoration && d.image != null) await precacheImage(d.image!.image, e);
      }
    });
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }
  await settle();
  if (then != null) {
    await then(t);
    await settle();
  }
  if (scroll > 0) {
    await t.drag(find.byType(Scrollable).last, Offset(0, -scroll), warnIfMissed: false);
    await settle();
  }
  await t.runAsync(() async {
    final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('build/screens/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  await t.pumpWidget(const SizedBox());
  store.dispose();
  debugDisableShadows = true;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Clock.fixed = now;
    LiveScene.posterOnly = true;
    Future<void> font(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(rootBundle.load(f));
      }
      await l.load();
    }
    await font('Mukta', [for (final w in ['light', 'regular', 'medium', 'semibold']) 'assets/fonts/mukta_$w.ttf']);
    await font('Tiro', ['assets/fonts/tiro_devanagari_hindi.ttf', 'assets/fonts/tiro_devanagari_hindi_italic.ttf']);
    await font('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
  });

  const light = Prefs(onboarded: true, appearance: Appearance.LIGHT);
  final off = MasterOff(start: now.millisecondsSinceEpoch - 1000, end: DateTime(2027, 1, 10, 21, 30).millisecondsSinceEpoch, reason: 'madhuban', handled: 1);
  void screen(String name, AppState Function() s, {Widget Function()? page, Widget Function()? home, int tab = 0, bool ios = false, Future<void> Function(WidgetTester)? then, double scroll = 0, Size size = const Size(393, 852)}) =>
      testWidgets(name, (t) => shot(t, name, s(), page: page?.call(), home: home?.call(), tab: tab, ios: ios, then: then, scroll: scroll, size: size));
  Future<void> Function(WidgetTester) tap(Finder f) => (t) async {
        await t.ensureVisible(f.first);
        await t.pump();
        await t.tap(f.first, warnIfMissed: false);
      };

  // Onboarding
  for (final (i, s) in Step1.values.indexed) {
    screen('01-onboarding-${i.toString().padLeft(2, '0')}-${s.name}', () => sample(prefs: const Prefs(mode: PracticeMode.AUTO)), home: () => Scaffold(body: Onboarding(at: s)));
  }

  // Today
  screen('02-today-dark', sample);
  screen('02-today-light', () => sample(prefs: light));
  screen('02-today-scrolled', sample, scroll: 420);
  for (var g = 1; g <= 4; g++) {
    screen('02-today-golden-$g', () => sample(all: true, prefs: g.isEven ? light : null).copyWith(goldCount: g));
  }
  screen('01-onboarding-drills-hindi', () => sample(prefs: const Prefs(language: 'hi')), home: () => const Scaffold(body: Onboarding(at: Step1.drills)));
  screen('02-today-hindi', () => sample(prefs: const Prefs(onboarded: true, appearance: Appearance.DARK, language: 'hi')));
  screen('02-today-empty', () => const AppState(prefs: Prefs(onboarded: true)));
  screen('02-today-small-phone', sample, size: const Size(360, 640));
  screen('03-mode-sheet', sample, then: tap(find.text('Home')));
  screen('03-master-off-card', () => sample().copyWith(masterOff: off));
  screen('03-master-off-card-light', () => sample(prefs: light).copyWith(masterOff: off));
  screen('03-master-off-mode-sheet', () => sample().copyWith(masterOff: off), then: tap(find.text('Off')));

  // The drill
  final d = starterDrills()[1];
  ActiveSession run(int sec, {int paused = 0}) => ActiveSession(drillId: d.id, startedAt: now.millisecondsSinceEpoch - sec * 1000, pausedAt: paused);
  screen('04-reminder', sample, home: () => DrillHost(args: {'id': d.id, 'stage': 0}));
  screen('04-session', () => sample().copyWith(active: run(20)), home: () => DrillHost(args: {'id': d.id, 'stage': 2}));
  screen('04-session-paused', () => sample().copyWith(active: run(70, paused: now.millisecondsSinceEpoch)), home: () => DrillHost(args: {'id': d.id, 'stage': 2}));
  screen('04-session-end', () => sample().copyWith(active: run(70)), home: () => DrillHost(args: {'id': d.id, 'stage': 2}), then: tap(find.byIcon(Icons.stop_rounded)));
  screen('04-complete', sample, home: () => Scaffold(body: CompleteScreen(d, onBack: () {}, onJourney: () {})));
  screen('04-complete-light', () => sample(prefs: light), home: () => Scaffold(body: CompleteScreen(d, onBack: () {}, onJourney: () {})));

  // When the live picture gives up, or is slow to come, still pictures show instead of black.
  testWidgets('04-stills', (t) => shot(t, '04-stills', sample(), home: SceneStills(sceneOf('panch'), () => 61000)));
  testWidgets('04-slow-scene', (t) async {
    LiveScene.posterOnly = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (c) async => null);
    await shot(t, '04-slow-scene', sample(), home: LiveScene(sceneOf('paramdham'), showPoster: false), then: (t) => t.pump(const Duration(seconds: 3)));
    LiveScene.posterOnly = true;
  });

  // The Android drill screen: the scene lies under Flutter's see-through window.
  testWidgets('the scene on its own layer: see-through when ready, a still while it loads again, stills when it fails', (t) async {
    LiveScene.posterOnly = false;
    LiveScene.stage = true;
    const ch = MethodChannel('smriti/stage');
    final sent = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async { sent.add(c); return null; });
    Future<void> native(String e, int token) async {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage('smriti/stage', const StandardMethodCodec().encodeMethodCall(MethodCall(e, token)), (_) {});
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
    }
    Widget scene(String key, {bool playing = true}) => Directionality(textDirection: TextDirection.ltr, child: LiveScene(sceneOf('paramdham'), key: ValueKey(key), playing: playing, showPoster: false, timeMs: () => 42000));
    await t.pumpWidget(scene('reminder'));
    final first = sent.single.arguments['token'] as int;
    expect((sent.single.method, sent.single.arguments['id']), ('show', 'paramdham'));
    expect(find.byType(Image), findsOneWidget);
    await native('ready', first);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(ColoredBox), findsNothing);   // nothing of Flutter's covers the scene

    // Begin: the session's scene takes over; the reminder's goodbye names its own token, so it can't stop the new one
    await t.pumpWidget(scene('session'));
    expect([for (final c in sent) c.method], ['show', 'show', 'hide']);
    final second = sent[1].arguments['token'] as int;
    expect(sent[2].arguments['token'], first);
    await native('ready', second);
    await t.pumpWidget(scene('session', playing: false));
    expect((sent.last.method, sent.last.arguments['on']), ('playing', false));

    // Loaded again, lighter: a still picture meanwhile, then on from the drill's own moment
    await native('reload', second);
    expect(find.byType(Image), findsOneWidget);
    await native('ready', second);
    expect((sent.last.method, sent.last.arguments['ms']), ('seek', 42000));
    expect(find.byType(Image), findsNothing);

    // Left for another app and back: the still picture stays until the drill goes on, then the scene follows from there
    await t.pumpWidget(scene('session'));
    await t.pump(const Duration(seconds: 1));
    LiveScene.hold();
    expect((sent.last.method, sent.last.arguments['on']), ('playing', false));
    await t.pumpWidget(scene('session', playing: false));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(Image), findsOneWidget);
    LiveScene.back();
    expect(sent.last.method, 'again');
    await native('reload', second);
    await native('ready', second);
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(Image), findsOneWidget);
    await t.pumpWidget(scene('session'));
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect((sent.last.method, sent.last.arguments['ms']), ('seek', 42000));
    expect(find.byType(Image), findsNothing);

    await native('fail', second);
    expect(find.byType(SceneStills), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    LiveScene.stage = false;
    LiveScene.posterOnly = true;
  });

  testWidgets('another app taking over stops the drill and its music, and no time passes', (t) async {
    final d = starterDrills().first, began = now.millisecondsSinceEpoch - 20000;
    await shot(t, '04-left-and-back', sample().copyWith(active: ActiveSession(drillId: d.id, startedAt: began)), home: const DrillHost(args: {'stage': 2}), then: (t) async {
      full.clear();
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.idle();   // no frame is drawn from here on
      expect([for (final c in full) if (c.method == 'musicPlay') c.arguments], [false]);
      expect(store.s.active!.isPaused, true);
      Clock.fixed = now.add(const Duration(minutes: 30));
      await t.pump(const Duration(seconds: 5));
      expect(store.s.active?.elapsedMs(Clock.ms()), 20000);
      expect(calls.last == 'musicLevel', false);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('Paused'), findsOneWidget);
      full.clear();
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await t.pump(const Duration(milliseconds: 100));
      expect([for (final c in full) if (c.method == 'musicPlay') c.arguments], [true]);
      expect(store.s.active!.elapsedMs(Clock.ms()), 20000);
    });
    Clock.fixed = now;
  });

  testWidgets('Today turns grey the moment a scheduled Master Off starts', (t) async {
    await shot(t, '02-master-off-on-time', sample().copyWith(masterOff: MasterOff(start: now.millisecondsSinceEpoch + 70000)), then: (t) async {
      store.update((s) => s);   // its timer was set while loading, in real time; now it is set in the test's own time
      expect(find.text('Smriti is off'), findsNothing);
      await t.pump(const Duration(seconds: 66));
      expect(find.text('Smriti is off'), findsNothing);
      Clock.fixed = now.add(const Duration(seconds: 70, milliseconds: 100));
      await t.pump(const Duration(seconds: 5));   // well before the screen's own refresh, which comes every 20 seconds
      await t.pump();
      expect(find.text('Smriti is off'), findsOneWidget);
    });
    Clock.fixed = now;
  });

  // Drills
  testWidgets('the time and length of a drill can be changed from its page and from its form', (t) async {
    await shot(t, '05-time-changed', sample(), page: const DrillDetailScreen('seed-panch-am'), then: (t) async {
      final before = store.s.drill('seed-panch-am')!;
      await t.tap(find.text('Time'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('1:00 PM'));
      await t.pump();
      await t.tap(find.text('Save'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(store.s.drill('seed-panch-am')!.minute, 780);
      await t.tap(find.text('Duration'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('10 min'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final d = store.s.drill('seed-panch-am')!;
      expect((d.duration, d.minute, d.scheduled, d.name, d.music), (10, 780, true, before.name, before.music));
    });
  });
  screen('05-my-drills', sample, tab: 1);
  screen('05-my-drills-light', () => sample(prefs: light), tab: 1, scroll: 300);
  screen('05-discover', sample, tab: 1, then: tap(find.text('Discover')));
  Collection col() => Content.collections.first;
  screen('05-collection', sample, page: () => Builder(builder: (_) => CollectionScreen(col())), scroll: 260);
  screen('05-collection-filter', sample, page: () => Builder(builder: (_) => CollectionScreen(col(), filter: 3)), scroll: 420);
  screen('05-collection-drill', sample, page: () => Builder(builder: (_) => DiscoverDetailScreen(col(), col().drills[2])), scroll: 200);
  screen('05-drill-detail', sample, page: () => const DrillDetailScreen('seed-panch-am'));
  screen('05-drill-detail-light', () => sample(prefs: light), page: () => const DrillDetailScreen('seed-panch-am'));
  screen('05-duration-sheet', sample, page: () => const DrillDetailScreen('seed-panch-am'), then: tap(find.text('Duration')));
  screen('05-schedule-sheet', sample, page: () => const DrillDetailScreen('seed-panch-am'), then: tap(find.text('Schedule')));
  screen('05-my-schedule', sample, page: () => const MyScheduleScreen());
  screen('05-new-drill', sample, page: () => const EditDrillScreen(null));
  screen('05-edit-drill', sample, page: () => const EditDrillScreen('seed-sakash'), scroll: 500);
  screen('05-edit-drill-time', sample, page: () => const EditDrillScreen('seed-panch-am'), scroll: 1200);

  // Bells
  screen('06-bells', sample, tab: 2);
  screen('06-bells-light', () => sample(prefs: light), tab: 2);
  for (final (i, l) in ['Bell sound', 'Interval', 'Rings each time', 'Gap between rings', 'Quiet at night'].indexed) {
    screen('06-bells-sheet-$i', sample, tab: 2, then: tap(find.text(l)));
  }

  // Journey
  screen('07-journey', sample, tab: 3);
  screen('07-journey-light', () => sample(prefs: light), tab: 3, scroll: 500);
  screen('07-journey-total', sample, page: () => const TotalScreen());
  screen('07-journey-day', sample, page: () => DayScreen(plusDays(today, -3)));
  screen('07-journey-history', sample, page: () => const HistoryScreen());

  // Settings and the rest
  screen('08-settings', sample, page: () => const SettingsScreen());
  screen('08-settings-mid', sample, page: () => const SettingsScreen(), scroll: 760);
  screen('08-settings-end', sample, page: () => const SettingsScreen(), scroll: 3000);
  screen('08-settings-ios', sample, page: () => const SettingsScreen(), ios: true, scroll: 700);
  screen('02-today-ios', sample, ios: true);
  screen('08-office-days', sample, page: () => const OfficeDaysScreen());
  screen('08-change-date', sample, page: () => const ChangeDateScreen());
  screen('09-teaching', sample, page: () => const TeachingScreen(null));
  final data = ShareData([for (final x in starterDrills().take(6)) DoneRow(x.name, x.id == 'seed-panch-am' ? 2 : 1, x.duration)], 29, 12, '30 Dec 2026', 'Shivam');
  for (var i = 0; i < 3; i++) {
    screen('10-share-chat-$i', sample, home: () => Material(child: Center(child: FittedBox(child: ShareImage(i, data, const ShareShow(name: true))))), size: const Size(360, 450));
    screen('10-share-story-$i', sample, home: () => Material(child: Center(child: ShareImage(i, data, const ShareShow(name: true), story: true))), size: const Size(360, 640));
  }
  screen('10-share-sheet', () => sample(all: true), then: tap(find.text('Share & inspire')));

  // Every tab in every language: nothing may throw or overflow.
  for (final l in ['hi', 'kn', 'ta', 'te']) {
    for (var tab = 0; tab < 4; tab++) {
      screen('11-$l-$tab', () => sample(prefs: Prefs(onboarded: true, language: l)), tab: tab);
    }
  }

  test('every picture the data names is in the app', () async {
    for (final s in scenes) {
      await rootBundle.load(s.poster);
      for (final (_, p) in s.stills) {
        await rootBundle.load('assets/live/stills/$p.webp');
      }
    }
    for (var i = 0; i < headers.length; i++) {
      await rootBundle.load(headerFor(plusDays(today, i)));
    }
  });
}
