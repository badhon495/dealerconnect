import 'package:dealerconnect/core/utils/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatPaisa', () {
    test('formats zero as ৳0.00', () {
      expect(formatPaisa(0), '৳0.00');
    });

    test('formats paisa without thousands separator', () {
      expect(formatPaisa(500), '৳5.00');
    });

    test('formats paisa with thousands separator', () {
      expect(formatPaisa(123450), '৳1,234.50');
    });

    test('formats negative amounts with a leading minus', () {
      expect(formatPaisa(-500), '-৳5.00');
      expect(formatPaisa(-123450), '-৳1,234.50');
    });
  });

  group('parseTakaToPaisa', () {
    test('parses a whole taka', () {
      expect(parseTakaToPaisa('1234'), 123400);
    });

    test('parses two decimal places', () {
      expect(parseTakaToPaisa('1234.50'), 123450);
    });

    test('parses one decimal place', () {
      expect(parseTakaToPaisa('1234.5'), 123450);
    });

    test('parses zero', () {
      expect(parseTakaToPaisa('0'), 0);
    });

    test('throws FormatException on invalid input', () {
      expect(() => parseTakaToPaisa('abc'), throwsFormatException);
      expect(() => parseTakaToPaisa('12.345'), throwsFormatException);
    });
  });
}
