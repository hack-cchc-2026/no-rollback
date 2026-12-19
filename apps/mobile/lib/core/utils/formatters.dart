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
