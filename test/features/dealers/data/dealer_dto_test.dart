import 'package:dealerconnect/core/db/app_database.dart' as db;
import 'package:dealerconnect/core/erp/seed/seed_dealers.dart';
import 'package:dealerconnect/features/dealers/data/dealer_dto.dart';
import 'package:dealerconnect/features/dealers/domain/dealer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DealerDto.fromSap', () {
    test('maps a normal seed record', () {
      final dto = DealerDto.fromSap(seedDealers.first);

      expect(dto.dealerId, '0000100023');
      expect(dto.name, 'Rahman Paint House');
      expect(dto.area, 'Uttara');
      expect(dto.lat, closeTo(23.8759, 1e-9));
      expect(dto.lng, closeTo(90.3795, 1e-9));
      expect(dto.creditLimitPaisa, 50000000);
      expect(dto.outstandingPaisa, 48750000);

      final dealer = dto.toDomain();
      expect(dealer.dealerId, '0000100023');
      expect(dealer.availableCreditPaisa, 1250000);
      expect(dealer.creditUsage, closeTo(0.975, 1e-9));
    });

    test('parses every seed dealer', () {
      for (final sap in seedDealers) {
        final dealer = DealerDto.fromSap(sap).toDomain();

        expect(dealer.dealerId, sap['KUNNR'], reason: 'KUNNR of $sap');
        expect(dealer.name, isNotEmpty, reason: 'NAME1 of $sap');
        expect(dealer.area, isNotNull, reason: 'ORT01 of $sap');
        expect(dealer.lat, isNotNull, reason: 'ZZLAT of $sap');
        expect(dealer.lng, isNotNull, reason: 'ZZLNG of $sap');
        expect(dealer.creditLimitPaisa, greaterThan(0));
        expect(dealer.outstandingPaisa, greaterThanOrEqualTo(0));
        expect(dealer.creditUsage, inInclusiveRange(0.0, 1.0));
      }
    });

    test('defaults missing or blank optional fields', () {
      final dto = DealerDto.fromSap(<String, Object?>{
        'KUNNR': '  0000100099  ',
        'NAME1': '  Test Dealer  ',
        'ORT01': '   ',
        'KLIMK': '',
        'SKFOR': null,
        'ZZLAT': '',
        'ZZLNG': 'not-a-number',
      });

      expect(dto.dealerId, '0000100099');
      expect(dto.name, 'Test Dealer');
      expect(dto.area, isNull);
      expect(dto.creditLimitPaisa, 0);
      expect(dto.outstandingPaisa, 0);
      expect(dto.lat, isNull);
      expect(dto.lng, isNull);
    });

    test('accepts numbers as well as strings for amounts and coordinates', () {
      final dto = DealerDto.fromSap(<String, Object?>{
        'KUNNR': 100099,
        'NAME1': 'Numeric Dealer',
        'KLIMK': 500000,
        'SKFOR': 487500.5,
        'ZZLAT': 23.8759,
        'ZZLNG': 90.3795,
      });

      expect(dto.dealerId, '100099');
      expect(dto.creditLimitPaisa, 50000000);
      expect(dto.outstandingPaisa, 48750050);
      expect(dto.lat, 23.8759);
      expect(dto.lng, 90.3795);
    });

    test('treats unparsable or unsupported coordinates as absent', () {
      for (final value in <Object?>[null, '', '  ', 'east', true, <int>[]]) {
        final dto = DealerDto.fromSap(<String, Object?>{
          'KUNNR': '0000100099',
          'NAME1': 'Dealer',
          'ZZLAT': value,
          'ZZLNG': value,
        });
        expect(dto.lat, isNull, reason: 'ZZLAT $value');
        expect(dto.lng, isNull, reason: 'ZZLNG $value');
      }
    });

    test('throws when KUNNR or NAME1 is missing or blank', () {
      final invalid = <Map<String, Object?>>[
        <String, Object?>{},
        <String, Object?>{'KUNNR': '0000100023'},
        <String, Object?>{'NAME1': 'Rahman Paint House'},
        <String, Object?>{'KUNNR': '   ', 'NAME1': 'Rahman Paint House'},
        <String, Object?>{'KUNNR': '0000100023', 'NAME1': '  '},
        <String, Object?>{'KUNNR': null, 'NAME1': 'Rahman Paint House'},
        <String, Object?>{'KUNNR': <String>[], 'NAME1': 'Rahman Paint House'},
      ];

      for (final sap in invalid) {
        expect(
          () => DealerDto.fromSap(sap),
          throwsFormatException,
          reason: 'should reject $sap',
        );
      }
    });

    test('throws on a malformed amount instead of silently zeroing it', () {
      expect(
        () => DealerDto.fromSap(<String, Object?>{
          'KUNNR': '0000100099',
          'NAME1': 'Dealer',
          'KLIMK': '5 lakh',
        }),
        throwsFormatException,
      );
    });
  });

  group('Dealer credit getters', () {
    test('availableCreditPaisa subtracts outstanding from the limit', () {
      const dealer = Dealer(
        dealerId: 'x',
        name: 'X',
        creditLimitPaisa: 100000,
        outstandingPaisa: 25000,
      );

      expect(dealer.availableCreditPaisa, 75000);
      expect(dealer.creditUsage, 0.25);
    });

    test('clamps creditUsage to 0..1 and survives a zero limit', () {
      const overLimit = Dealer(
        dealerId: 'x',
        name: 'X',
        creditLimitPaisa: 100000,
        outstandingPaisa: 250000,
      );
      const inCredit = Dealer(
        dealerId: 'x',
        name: 'X',
        creditLimitPaisa: 100000,
        outstandingPaisa: -5000,
      );
      const noLimitNothingOwed = Dealer(
        dealerId: 'x',
        name: 'X',
        creditLimitPaisa: 0,
        outstandingPaisa: 0,
      );
      const noLimitOwed = Dealer(
        dealerId: 'x',
        name: 'X',
        creditLimitPaisa: 0,
        outstandingPaisa: 500,
      );

      expect(overLimit.creditUsage, 1.0);
      expect(overLimit.availableCreditPaisa, -150000);
      expect(inCredit.creditUsage, 0.0);
      expect(noLimitNothingOwed.creditUsage, 0.0);
      expect(noLimitOwed.creditUsage, 1.0);
    });
  });

  group('toCompanion and dealerFromRow', () {
    test('builds a dealers companion stamped with updatedAt', () {
      final updatedAt = DateTime.utc(2026, 12, 20, 10, 30);
      final companion = DealerDto.fromSap(
        seedDealers.first,
      ).toCompanion(updatedAt: updatedAt);

      expect(companion.id.value, '0000100023');
      expect(companion.name.value, 'Rahman Paint House');
      expect(companion.area.value, 'Uttara');
      expect(companion.lat.value, closeTo(23.8759, 1e-9));
      expect(companion.lng.value, closeTo(90.3795, 1e-9));
      expect(companion.creditLimitPaisa.value, 50000000);
      expect(companion.outstandingPaisa.value, 48750000);
      expect(companion.updatedAt.value, updatedAt);
    });

    test('writes nulls so a pull clears stale optional values', () {
      final companion = DealerDto.fromSap(<String, Object?>{
        'KUNNR': '0000100099',
        'NAME1': 'Dealer',
      }).toCompanion(updatedAt: DateTime.utc(2026, 12, 20));

      expect(companion.area.present, isTrue);
      expect(companion.area.value, isNull);
      expect(companion.lat.value, isNull);
      expect(companion.lng.value, isNull);
    });

    test('round-trips a stored row back to the domain model', () {
      final row = db.Dealer(
        id: '0000100023',
        name: 'Rahman Paint House',
        area: 'Uttara',
        lat: 23.8759,
        lng: 90.3795,
        creditLimitPaisa: 50000000,
        outstandingPaisa: 48750000,
        updatedAt: DateTime.utc(2026, 12, 20),
      );

      final dealer = dealerFromRow(row);

      expect(dealer.dealerId, '0000100023');
      expect(dealer.name, 'Rahman Paint House');
      expect(dealer.area, 'Uttara');
      expect(dealer.lat, 23.8759);
      expect(dealer.lng, 90.3795);
      expect(dealer.creditLimitPaisa, 50000000);
      expect(dealer.outstandingPaisa, 48750000);
    });

    test('keeps a row without area or coordinates usable', () {
      final dealer = dealerFromRow(
        db.Dealer(
          id: '0000100099',
          name: 'Dealer',
          creditLimitPaisa: 0,
          outstandingPaisa: 0,
          updatedAt: DateTime.utc(2026, 12, 20),
        ),
      );

      expect(dealer.area, isNull);
      expect(dealer.lat, isNull);
      expect(dealer.lng, isNull);
    });
  });
}
