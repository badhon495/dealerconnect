import 'package:dealerconnect/core/utils/date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatShortDate uses a short month name', () {
    expect(formatShortDate(DateTime(2026, 12, 20)), '20 Dec 2026');
    expect(formatShortDate(DateTime(2026, 1, 5)), '5 Jan 2026');
    expect(formatShortDate(DateTime(2026, 9, 30)), '30 Sep 2026');
  });
}
