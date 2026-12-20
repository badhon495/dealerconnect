/// Formats a date as a short, readable label such as `20 Dec 2026`.
///
/// Hand-rolled because the app adds no `intl` dependency; the demo is
/// English-only, so a fixed month table is enough.
String formatShortDate(DateTime date) {
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  // Timestamps are stored in UTC; the rep reads them in their own time zone.
  final local = date.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

/// Formats a time as a 24-hour `HH:mm` clock label.
///
/// Used for "last synced" and retry hints where the date is already obvious.
String formatClockTime(DateTime time) {
  final local = time.toLocal();
  return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

/// Formats a time as `HH:mm:ss`, for retry hints where seconds matter.
String formatClockTimeWithSeconds(DateTime time) {
  return '${formatClockTime(time)}:${_twoDigits(time.toLocal().second)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
