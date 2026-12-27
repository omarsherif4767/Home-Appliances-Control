// Small text helpers used by the screens.

String _two(int n) => n.toString().padLeft(2, '0');

/// 27.5 -> "27.5"
String formatTemperature(double celsius) => celsius.toStringAsFixed(1);

/// 14:05:09
String formatTime(DateTime t) =>
    '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

/// 06/12/2026
String formatDate(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}';

/// true when both times are on the same calendar day.
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today", "Yesterday" or the date.
String formatDay(DateTime t, DateTime now) {
  if (isSameDay(t, now)) return 'Today';
  if (isSameDay(t, DateTime(now.year, now.month, now.day - 1))) {
    return 'Yesterday';
  }
  return formatDate(t);
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Title of one day in the door log: "Today · 10/12/2026",
/// "Yesterday · 09/12/2026" or "Monday · 07/12/2026".
String formatDayTitle(DateTime t, DateTime now) {
  final day = formatDay(t, now);
  final name = day == formatDate(t) ? _weekdays[t.weekday - 1] : day;
  return '$name · ${formatDate(t)}';
}

/// "today at 14:05:09", "yesterday at 14:05:09" or
/// "on 05/12/2026 at 14:05:09".
String formatWhen(DateTime t) {
  final day = formatDay(t, DateTime.now());
  final word = day.contains('/') ? 'on $day' : day.toLowerCase();
  return '$word at ${formatTime(t)}';
}
