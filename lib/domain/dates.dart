/// Calendar dates as `yyyy-mm-dd` strings, the form the operator types and
/// the logbook prints. Local time for "today"; UTC for recording stamps.
library;

bool isDate(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s.trim());
  if (m == null) return false;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final dt = DateTime.utc(y, mo, d);
  return dt.year == y && dt.month == mo && dt.day == d;
}

String isoOf(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-'
    '${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// `2026-12-28 10:42` in Indian Standard Time (UTC+05:30), whatever zone
/// the phone is set to, so a log line reads the same on every device.
String stampOf(DateTime t) {
  final l = t.toUtc().add(const Duration(hours: 5, minutes: 30));
  return '${isoOf(l)} ${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

/// Whole minutes between two instants, never negative.
int minutesBetween(DateTime a, DateTime b) {
  final m = b.difference(a).inSeconds;
  return m <= 0 ? 0 : (m + 30) ~/ 60;
}
