const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String _two(int value) => value.toString().padLeft(2, '0');

String formatTime(DateTime value) =>
    '${_two(value.hour)}:${_two(value.minute)}';

String formatDate(DateTime value) =>
    '${value.day} ${_months[value.month - 1]} ${value.year}';

/// "Hoy", "Ayer" or "18 dic 2026", by calendar day.
String dayLabel(DateTime value, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(value.year, value.month, value.day);
  return switch (today.difference(day).inDays) {
    0 => 'Hoy',
    1 => 'Ayer',
    _ => formatDate(value),
  };
}

/// "Hoy 10:42", "Ayer 16:20" or "18 dic 10:42".
String formatMoment(DateTime value, DateTime now) =>
    '${dayLabel(value, now)} ${formatTime(value)}';

/// "24 min", "1 h 05 min".
String formatDuration(Duration value) {
  final minutes = value.inMinutes;
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${_two(minutes % 60)} min';
}

/// "12:34" or "1:02:03", for running timers.
String formatClock(Duration value) {
  final hours = value.inHours;
  final base = '${_two(value.inMinutes % 60)}:${_two(value.inSeconds % 60)}';
  return hours > 0 ? '$hours:$base' : base;
}

/// 14.5 is "14:30".
String formatHourOfDay(double hour) {
  final minutes = (hour * 60).round();
  return '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
}

const _weekdayShort = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

/// "Lun" to "Dom"; [weekday] follows [DateTime.weekday] (1 is Monday).
String weekdayShort(int weekday) => _weekdayShort[weekday - 1];

/// "18 DIC 2026", for headers.
String formatDateUpper(DateTime value) => formatDate(value).toUpperCase();

/// "14 – 20 DIC 2026", "28 NOV – 4 DIC 2026" or the whole date when the
/// range spans years. [last] is inclusive.
String formatDateRange(DateTime first, DateTime last) {
  if (first.year != last.year) {
    return '${formatDateUpper(first)} – ${formatDateUpper(last)}';
  }
  final end = formatDateUpper(last);
  final month = _months[first.month - 1].toUpperCase();
  return first.month == last.month
      ? '${first.day} – $end'
      : '${first.day} $month – $end';
}
