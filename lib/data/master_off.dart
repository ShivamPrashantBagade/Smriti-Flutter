import '../core/i18n.dart';
import 'logic.dart';
import 'models.dart';
import 'time.dart';

enum OffEvent { eveStart, start, eveEnd, end, check3, check7, checkWeek }

/// "The evening before" a time: 8 PM on the day before it.
int _eve(int ms) => at(plusDays(dayOf(fromMs(ms)), -1), 1200).millisecondsSinceEpoch;

/// Check-in [n] of an open-ended Master Off (3 days, 7 days, then weekly), moved to 10 AM if it would come at night.
int _checkIn(MasterOff m, int n) {
  final s = fromMs(m.start), days = n == 0 ? 3 : n == 1 ? 7 : 7 * n;
  var day = plusDays(dayOf(s), days), min = minuteOf(s);
  if (min < 480) {
    min = 600;
  } else if (min >= 1320) {
    day = plusDays(day, 1);
    min = 600;
  }
  return at(day, min).millisecondsSinceEpoch;
}

/// The events of [m] in time order, with check-ins up to [until].
List<(int, OffEvent)> masterOffEvents(MasterOff m, int until) {
  final out = <(int, OffEvent)>[];
  final eve = _eve(m.start);
  if (eve < m.start) out.add((eve, OffEvent.eveStart));
  out.add((m.start, OffEvent.start));
  if (m.end != 0) {
    final e = _eve(m.end);
    if (e > m.start && e < m.end) out.add((e, OffEvent.eveEnd));
    out.add((m.end, OffEvent.end));
  } else {
    for (var n = 0; n <= 600; n++) {
      final t = _checkIn(m, n);
      out.add((t, n == 0 ? OffEvent.check3 : n == 1 ? OffEvent.check7 : OffEvent.checkWeek));
      if (t > until) break;
    }
  }
  return out..sort((a, b) => a.$1.compareTo(b.$1));
}

/// "Sun 10 Jan, 9:30 PM", in the app's language.
String whenText(int ms) {
  final t = fromMs(ms);
  return tr('${dayDMon(dayOf(t))}, ${fmtClock(t)}');
}

String offTime(int ms) => fmtClock(fromMs(ms));

String greeting(String reason) => lt(switch (reason) {
      'madhuban' => 'Enjoy Madhuban 🙏', 'travel' => 'Safe travels 🙏', 'retreat' => 'Enjoy your retreat 🙏', _ => 'Om Shanti 🙏'
    });

String reasonLabel(String reason) =>
    lt(switch (reason) { 'madhuban' => 'Madhuban', 'travel' => 'Travelling', 'retreat' => 'Retreat', _ => 'Other' });

/// "Your next drill is Soul Consciousness at 10:00 AM." (today or tomorrow), or "".
String nextDrillLine(AppState s, DateTime now) {
  final n = nextDrill(s, now);
  if (n == null) return '';
  return switch (daysBetween(dayOf(now), dayOf(n.when))) {
    0 => lt('Your next drill is {1} at {2}.', tr(n.drill.name), fmtClock(n.when)),
    1 => lt('Your next drill is {1} tomorrow at {2}.', tr(n.drill.name), fmtClock(n.when)),
    _ => '',
  };
}

/// Title, body and action buttons of an event's notification (the end is "Welcome back").
(String, String, List<String>) offMessage(AppState s, MasterOff m, OffEvent e, DateTime when) {
  final g = greeting(m.reason);
  return switch (e) {
    OffEvent.eveStart => (lt('Master Off starts tomorrow at {1}', offTime(m.start)), g, ['change', 'cancelOff']),
    OffEvent.start => (lt('Smriti is off now'),
        '$g ${m.end != 0 ? lt('Back on {1}.', whenText(m.end)) : lt("Turn it on whenever you're ready.")}', ['turnOn']),
    OffEvent.eveEnd => (lt('Smriti turns back on tomorrow at {1} 🙏', offTime(m.end)), '', ['turnOn', 'change']),
    OffEvent.end => (lt('Welcome back 🙏'), '${lt('Smriti is on again.')} ${nextDrillLine(s.copyWith(clearMasterOff: true), when)}'.trim(), []),
    OffEvent.check3 => (lt('Smriti has been off for 3 days'), lt('Ready to start your Smriti Bells and drills again?'), ['turnOn', 'keepOff']),
    OffEvent.check7 => (lt('Smriti has been off for a week'), lt("Turn it on whenever you're ready 🙏"), ['turnOn', 'keepOff']),
    OffEvent.checkWeek => (lt('Smriti is still off'), lt('Your drills are waiting for you 🙏'), ['turnOn', 'keepOff']),
  };
}
