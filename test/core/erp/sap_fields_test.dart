import 'package:dealerconnect/core/erp/sap_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sapRequiredText', () {
    test('trims text and accepts numeric keys', () {
      expect(sapRequiredText(' 0000100023 ', 'KUNNR'), '0000100023');
      expect(sapRequiredText(100023, 'KUNNR'), '100023');
    });

    test('throws on missing, blank or unsupported values', () {
      for (final value in <Object?>[null, '', '   ', <String>[], true]) {
        expect(
          () => sapRequiredText(value, 'KUNNR'),
          throwsFormatException,
          reason: 'should reject $value',
        );
      }
    });
  });

  group('sapOptionalText', () {
    test('trims text, keeps numbers and maps blanks to null', () {
      expect(sapOptionalText(' Uttara '), 'Uttara');
      expect(sapOptionalText(12), '12');
      expect(sapOptionalText('   '), isNull);
      expect(sapOptionalText(null), isNull);
      expect(sapOptionalText(<String>[]), isNull);
    });
  });

  group('sapAmountPaisa', () {
    test('reads decimal strings and numbers in taka as paisa', () {
      expect(sapAmountPaisa('487500.00', 'SKFOR'), 48750000);
      expect(sapAmountPaisa(' 12.5 ', 'SKFOR'), 1250);
      expect(sapAmountPaisa(487500, 'SKFOR'), 48750000);
      expect(sapAmountPaisa(12.345, 'SKFOR'), 1235);
    });

    test('treats missing or blank amounts as zero', () {
      expect(sapAmountPaisa(null, 'KLIMK'), 0);
      expect(sapAmountPaisa('', 'KLIMK'), 0);
      expect(sapAmountPaisa('   ', 'KLIMK'), 0);
    });

    test('throws on malformed or non-finite amounts', () {
      for (final value in <Object?>[
        '5 lakh',
        '1,234.50',
        double.nan,
        double.infinity,
        <String>[],
      ]) {
        expect(
          () => sapAmountPaisa(value, 'KLIMK'),
          throwsFormatException,
          reason: 'should reject $value',
        );
      }
    });
  });

  group('sapCoordinate', () {
    test('reads strings and numbers as doubles', () {
      expect(sapCoordinate('23.8759'), 23.8759);
      expect(sapCoordinate(90.3795), 90.3795);
    });

    test('returns null for missing, blank or unparsable values', () {
      for (final value in <Object?>[null, '', '  ', 'east', double.nan, true]) {
        expect(sapCoordinate(value), isNull, reason: 'should ignore $value');
      }
    });
  });

  test('sapStock reads whole packs and keeps bad values unknown', () {
    expect(sapStock('120.000'), 120);
    expect(sapStock(7), 7);
    expect(sapStock('0.000'), 0);
    expect(sapStock('-4.000'), 0);
    for (final unknown in <Object?>[null, '', 'many', 'NaN']) {
      expect(sapStock(unknown), isNull, reason: '$unknown');
    }
  });
}
