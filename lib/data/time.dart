/// Dates and clock times. A calendar day is a UTC midnight [DateTime] (made by [dayOf]), so adding days is always exact;
/// a moment is a normal local [DateTime] or epoch milliseconds.
library;

/// The app's clock; tests and screenshots set [fixed].
class Clock {
  static DateTime? fixed;
  static DateTime now() => fixed ?? DateTime.now();
  static int ms() => now().millisecondsSinceEpoch;
  static DateTime today() => dayOf(now());
}

DateTime dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
DateTime plusDays(DateTime day, int n) => DateTime.utc(day.year, day.month, day.day + n);
int epochDay(DateTime day) => day.millisecondsSinceEpoch ~/ 86400000;
int daysBetween(DateTime a, DateTime b) => epochDay(b) - epochDay(a);
String iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
DateTime? parseDay(String? s) {
  if (s == null || s.isEmpty) return null;
  final t = DateTime.tryParse(s);
  return t == null ? null : dayOf(t);
}

/// The moment [min] minutes into [day], on this phone's clock.
DateTime at(DateTime day, int min) => DateTime(day.year, day.month, day.day, min ~/ 60, min % 60);
DateTime fromMs(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
int minuteOf(DateTime t) => t.hour * 60 + t.minute;

const shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const longDays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const letterDays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const shortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const longMonths = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "3:15 PM"
String fmtTime(int min) {
  final m = min % 1440;
  final h = m ~/ 60;
  return '${h % 12 == 0 ? 12 : h % 12}:${(m % 60).toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

String fmtClock(DateTime t) => fmtTime(minuteOf(t));
String fmtHours(int a, int b) => '${fmtTime(a)} – ${fmtTime(b)}';
String dMon(DateTime d) => '${d.day} ${shortMonths[d.month - 1]}';
String dMonth(DateTime d) => '${d.day} ${longMonths[d.month - 1]}';
String dMonY(DateTime d) => '${dMon(d)} ${d.year}';
String dayDMon(DateTime d) => '${shortDays[d.weekday - 1]} ${dMon(d)}';
String weekdayDMon(DateTime d) => '${longDays[d.weekday - 1]}, ${dMon(d)}';
String weekdayDMonth(DateTime d) => '${longDays[d.weekday - 1]}, ${dMonth(d)}';
String monthYear(DateTime d) => '${longMonths[d.month - 1]} ${d.year}';

const _words = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
  'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen', 'twenty'];
String numberWord(int n) {
  final w = n >= 0 && n < _words.length ? _words[n] : '$n';
  return w[0].toUpperCase() + w.substring(1);
}
