import 'package:dealerconnect/core/erp/odata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OData envelopes', () {
    test('wrapList and unwrapList round-trip', () {
      final records = <Map<String, Object?>>[
        <String, Object?>{'KUNNR': '0000100023', 'NAME1': 'Rahman Paint House'},
        <String, Object?>{
          'KUNNR': '0000100024',
          'NAME1': 'Mirpur Paint Palace',
        },
      ];

      final wrapped = wrapList(records);

      expect(wrapped.keys, <String>['d']);
      expect((wrapped['d']! as Map<String, Object?>)['results'], records);
      expect(unwrapList(wrapped), records);
    });

    test('wrapEntity and unwrapEntity round-trip', () {
      final entity = <String, Object?>{
        'VBELN': '0000001234',
        'ERDAT': '20261220',
      };

      final wrapped = wrapEntity(entity);

      expect(wrapped, <String, Object?>{
        'd': <String, Object?>{'VBELN': '0000001234', 'ERDAT': '20261220'},
      });
      expect(unwrapEntity(wrapped), entity);
    });

    test('unwrapList accepts decoded dynamic maps', () {
      final Object decoded = <dynamic, dynamic>{
        'd': <dynamic, dynamic>{
          'results': <dynamic>[
            <dynamic, dynamic>{'MATNR': 'DC-EXT-004'},
          ],
        },
      };

      expect(unwrapList(decoded), <Map<String, Object?>>[
        <String, Object?>{'MATNR': 'DC-EXT-004'},
      ]);
    });

    test('unwrapList throws FormatException on wrong shapes', () {
      final malformed = <Object?>[
        null,
        'not a map',
        <Object?>[],
        <String, Object?>{},
        <String, Object?>{'d': null},
        <String, Object?>{'d': 'oops'},
        <String, Object?>{'d': <String, Object?>{}},
        <String, Object?>{
          'd': <String, Object?>{'results': 'not a list'},
        },
        <String, Object?>{
          'd': <String, Object?>{
            'results': <Object?>['not a map'],
          },
        },
        <Object?, Object?>{
          'd': <Object?, Object?>{
            'results': <Object?>[
              <Object?, Object?>{1: 'non-string key'},
            ],
          },
        },
      ];

      for (final payload in malformed) {
        expect(
          () => unwrapList(payload),
          throwsFormatException,
          reason: 'should reject $payload',
        );
      }
    });

    test('unwrapEntity throws FormatException on wrong shapes', () {
      final malformed = <Object?>[
        null,
        'not a map',
        <Object?>[],
        <String, Object?>{},
        <String, Object?>{'d': null},
        <String, Object?>{'d': <Object?>[]},
        <Object?, Object?>{
          'd': <Object?, Object?>{1: 'non-string key'},
        },
      ];

      for (final payload in malformed) {
        expect(
          () => unwrapEntity(payload),
          throwsFormatException,
          reason: 'should reject $payload',
        );
      }
    });
  });

  group('parseSapAmountToPaisa', () {
    test('parses plain, fractional, negative and padded amounts', () {
      expect(parseSapAmountToPaisa('1234.5'), 123450);
      expect(parseSapAmountToPaisa('1234.50'), 123450);
      expect(parseSapAmountToPaisa('-10.00'), -1000);
      expect(parseSapAmountToPaisa(' 12 '), 1200);
      expect(parseSapAmountToPaisa('0'), 0);
      expect(parseSapAmountToPaisa('-0.05'), -5);
      expect(parseSapAmountToPaisa('500000.00'), 50000000);
    });

    test('throws FormatException on malformed input', () {
      final malformed = <String>[
        '',
        '   ',
        'abc',
        '12.',
        '.50',
        '12.345',
        '1,234.50',
        'BDT 12',
        '12 34',
        '--12',
        '+-12',
        '1e3',
      ];

      for (final input in malformed) {
        expect(
          () => parseSapAmountToPaisa(input),
          throwsFormatException,
          reason: 'should reject "$input"',
        );
      }
    });
  });

  group('formatPaisaAsSapAmount', () {
    test('formats paisa with two decimals and no separators', () {
      expect(formatPaisaAsSapAmount(123450), '1234.50');
      expect(formatPaisaAsSapAmount(50000000), '500000.00');
      expect(formatPaisaAsSapAmount(1200), '12.00');
      expect(formatPaisaAsSapAmount(0), '0.00');
      expect(formatPaisaAsSapAmount(5), '0.05');
      expect(formatPaisaAsSapAmount(-1000), '-10.00');
      expect(formatPaisaAsSapAmount(-5), '-0.05');
    });

    test('round-trips with parseSapAmountToPaisa', () {
      for (final paisa in <int>[0, 5, 1200, 123450, 50000000, -1000, -5]) {
        expect(parseSapAmountToPaisa(formatPaisaAsSapAmount(paisa)), paisa);
      }
    });
  });
}
