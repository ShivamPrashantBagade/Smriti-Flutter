import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/i18n.dart';
import 'core/native.dart';
import 'core/store.dart';
import 'data/catalogue.dart';
import 'data/logic.dart';
import 'data/media.dart';
import 'data/models.dart';
import 'data/time.dart';
import 'ui/bells.dart';
import 'ui/drill.dart';
import 'ui/drills.dart';
import 'ui/journey.dart';
import 'ui/kit.dart';
import 'ui/master_off.dart';
import 'ui/onboarding.dart';
import 'ui/teaching.dart';
import 'ui/theme.dart';
import 'ui/today.dart';

class SmritiApp extends StatelessWidget {
  const SmritiApp(this.store, {super.key, this.home});
  final Store store;
  final Widget? home;
  @override
  Widget build(BuildContext context) => StoreScope(store: store, child: Builder(builder: (context) {
        final p = context.store.s.prefs;
        final dark = switch (p.appearance) {
          Appearance.LIGHT => false,
          Appearance.DARK => true,
          _ => MediaQuery.maybePlatformBrightnessOf(context) == Brightness.dark,
        };
        final pal = dark ? night : dawn;
        return PaletteScope(palette: pal, lang: p.language, child: MaterialApp(title: 'Smriti', debugShowCheckedModeBanner: false, theme: smritiTheme(pal),
            builder: (context, child) {
              // Very large system text is held to 1.3x, so buttons and cards keep their shape.
              final m = MediaQuery.of(context);
              return MediaQuery(data: m.copyWith(textScaler: m.textScaler.clamp(maxScaleFactor: 1.3)), child: child!);
            },
            home: home ?? const _Root()));
      }));
}

/// Dark or light status-bar icons for the screen below it.
class Bars extends StatelessWidget {
  const Bars({super.key, required this.lightIcons, required this.child});
  final bool lightIcons;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    // Before Android 10 the app can't draw behind the navigation bar, so the bar takes the page's own colour.
    final old = context.readStore.sdk < 29, light = old ? context.c.dark : lightIcons;
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: (lightIcons ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: old ? context.c.canvas : Colors.transparent,
            systemNavigationBarIconBrightness: light ? Brightness.light : Brightness.dark, systemNavigationBarContrastEnforced: false), child: child);
  }
}

/// Opens a page inside the app. While Smriti is off (Master Off) every page is greyed a little.
Future<void> openPage(BuildContext context, Widget page) => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => Shell(page)));

class Shell extends StatelessWidget {
  const Shell(this.page, {super.key});
  final Widget page;
  @override
  Widget build(BuildContext context) => Bars(lightIcons: context.c.dark, child: Scaffold(backgroundColor: context.c.canvas, body: Greyed(isOff(context), child: page)));
}

bool isOff(BuildContext context) => context.store.s.masterOff?.isOff(Clock.ms()) ?? false;

/// Starts (or tries) a drill now. Android opens it in its own screen; on the iPhone it is a page over the app.
Future<void> beginDrill(BuildContext context, String id, {int stage = 1}) async {
  final s = context.readStore, office = liveMode(s.s, Clock.now()) == LiveMode.office;
  final args = {'id': id, 'stage': stage, 'office': office};
  if (!s.ios) {
    await Native.call('openDrill', args);
    return;
  }
  openDrillPage(Navigator.of(context), args);
}

bool _drillOpen = false;

/// The home screen's context, for a drill page that closes into a tab.
BuildContext? homeContext;
void openDrillPage(NavigatorState nav, Map args) {
  if (_drillOpen) return;
  _drillOpen = true;
  nav.push(PageRouteBuilder(pageBuilder: (_, _, _) => DrillHost(args: args), transitionDuration: const Duration(milliseconds: 300),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child))).whenComplete(() => _drillOpen = false);
}

void tryDrill(BuildContext context, String catalogueId) => beginDrill(context, '$tryPrefix$catalogueId');

class _Root extends StatelessWidget {
  const _Root();
  @override
  Widget build(BuildContext context) => context.store.s.prefs.onboarded ? const Home()
      : Bars(lightIcons: context.c.dark, child: Scaffold(backgroundColor: context.c.canvas, body: const Onboarding()));
}

class Home extends StatefulWidget {
  const Home({super.key, this.tab = 0});
  final int tab;
  static void go(BuildContext context, int tab) =>
      (context is StatefulElement && context.state is _HomeState ? context.state as _HomeState : context.findAncestorStateOfType<_HomeState>())?._go(tab);
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  late int _tab = widget.tab;
  late final Store _store = context.readStore;
  final _off = <void Function()>[];
  static const _tabs = [('Today', Icons.today_outlined), ('Drills', Icons.list_outlined), ('Smriti Bells', Icons.notifications_none_outlined), ('Journey', Icons.adjust_outlined)];
  static const _routes = ['today', 'drills', 'bells', 'journey'];

  void _go(int i) => setState(() => _tab = i);

  @override
  void initState() {
    super.initState();
    homeContext = context;
    WidgetsBinding.instance.addObserver(this);
    _off.add(Native.on('route', (r) => _route(r as String)));
    _off.add(Native.on('pendingActions', (_) => _store.resumed()));
    _off.add(Native.on('drill', (d) => openDrillPage(Navigator.of(context), d as Map)));
    _store.message.addListener(_message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Decode the home header and the posters now, so screens open without a pause.
      for (final a in [headerFor(Clock.today()), for (final s in scenes) s.poster]) {
        precacheImage(AssetImage(a), context);
      }
      final r = _store.route, d = _store.drillArgs;
      _store.route = null;
      if (r != null) _route(r);
      if (d != null && _store.ios) {
        _store.drillArgs = null;
        openDrillPage(Navigator.of(context), d);
      } else if (_store.s.active != null) {
        // A drill was running when the app was closed: go back to it.
        beginDrill(context, _store.s.active!.drillId, stage: 2);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.message.removeListener(_message);
    for (final f in _off) {
      f();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _store.resumed();
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) _store.flushPlan();
    if (state == AppLifecycleState.paused) Native.quiet();   // a preview does not play on in another app
  }

  void _message() {
    final m = _store.message.value;
    if (m == null) return;
    _store.message.value = null;
    toast(context, m);
  }

  void _route(String r) {
    if (!_drillOpen) Navigator.of(context).popUntil((x) => x.isFirst);
    if (r == 'masteroff') {
      _go(0);
      showMasterOffSheet(context);
    } else if (r.startsWith('teaching')) {
      final i = r.indexOf('/');
      openPage(context, TeachingScreen(i < 0 ? null : r.substring(i + 1)));
    } else {
      final i = _routes.indexOf(r);
      if (i >= 0) _go(i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, off = isOff(context);
    return PopScope(canPop: _tab == 0, onPopInvokedWithResult: (did, _) { if (!did) _go(0); }, child: Scaffold(
        backgroundColor: c.canvas,
        body: Bars(lightIcons: c.dark, child: IndexedStack(index: _tab, children: [
          const TodayScreen(),
          for (final (i, w) in const [DrillsScreen(), BellsScreen(), JourneyScreen()].indexed)
            _Lazy(on: _tab == i + 1, child: Greyed(off, child: w)),
        ])),
        bottomNavigationBar: Greyed(off, child: NavigationBarTheme(
            data: NavigationBarThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent, elevation: 0, indicatorColor: c.primaryContainer, height: 72,
                iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? c.onPrimaryContainer : c.inkMuted)),
                labelTextStyle: WidgetStateProperty.resolveWith((s) => ts(12, 16, w5).copyWith(color: s.contains(WidgetState.selected) ? c.ink : c.inkMuted))),
            child: NavigationBar(selectedIndex: _tab, onDestinationSelected: (i) { Native.tick(); _go(i); },
                destinations: [for (final (l, i) in _tabs) NavigationDestination(icon: Icon(i), label: tr(l))])))));
  }
}

/// Builds a tab the first time it is opened, and pauses its timers and animations while another tab shows.
class _Lazy extends StatefulWidget {
  const _Lazy({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<_Lazy> createState() => _LazyState();
}

class _LazyState extends State<_Lazy> {
  bool _made = false;
  @override
  Widget build(BuildContext context) {
    _made |= widget.on;
    return _made ? TickerMode(enabled: widget.on, child: widget.child) : const SizedBox();
  }
}
