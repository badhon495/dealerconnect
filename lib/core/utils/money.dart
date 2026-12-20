/// Formats an integer number of paisa as a BDT amount.
///
/// Example: `123450` becomes `৳1,234.50`. Negative amounts keep the `-`
/// sign in front of the `৳` (e.g. `-500` becomes `-৳5.00`).
String formatPaisa(int paisa) {
  final sign = paisa < 0 ? '-' : '';
  final abs = paisa.abs();
  final rupees = abs ~/ 100;
  final cents = abs % 100;
  final text =
      '৳${_groupThousands(rupees)}.${cents.toString().padLeft(2, '0')}';
  return sign + text;
}

/// Parses a Taka amount (e.g. `1234.50`) into an integer number of paisa.
///
/// Throws [FormatException] for anything that is not a plain decimal number.
int parseTakaToPaisa(String input) {
  final trimmed = input.trim();
  final match = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
  if (match == null) {
    throw FormatException('Invalid Taka amount: $input');
  }
  final negative = match.group(1)!.isNotEmpty;
  final whole = int.parse(match.group(2)!);
  final fraction = match.group(3) ?? '';
  final paisa =
      whole * 100 +
      (fraction.isEmpty ? 0 : int.parse(fraction.padRight(2, '0')));
  return negative ? -paisa : paisa;
}

/// Groups an integer with commas every three digits (e.g. `1234567` -> `1,234,567`).
String _groupThousands(int value) {
  final text = value.toString();
  final groups = <String>[];
  var end = text.length;
  while (end > 0) {
    final start = end >= 3 ? end - 3 : 0;
    groups.insert(0, text.substring(start, end));
    end = start;
  }
  return groups.join(',');
}
