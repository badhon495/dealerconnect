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
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
