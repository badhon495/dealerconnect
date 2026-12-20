import 'package:dealerconnect/core/utils/geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('haversineMeters', () {
    test('matches the known Zia airport → Shahbag distance', () {
      // About 11.6 km; within 1% covers different Earth-radius conventions.
      final distance = haversineMeters(23.8433, 90.3978, 23.7389, 90.3958);
      expect(distance, closeTo(11600, 116));
    });

    test('is zero for the same point', () {
      expect(haversineMeters(23.75, 90.39, 23.75, 90.39), 0);
    });

    test('0.001 degree of latitude is about 111 m', () {
      expect(haversineMeters(23.75, 90.39, 23.751, 90.39), closeTo(111, 1));
    });

    test('is symmetric', () {
      final there = haversineMeters(23.75, 90.39, 23.78, 90.41);
      final back = haversineMeters(23.78, 90.41, 23.75, 90.39);
      expect(there, closeTo(back, 1e-9));
    });
  });

  group('formatDistance', () {
    test('shows metres below a kilometre', () {
      expect(formatDistance(85), '85 m');
      expect(formatDistance(84.6), '85 m');
      expect(formatDistance(199), '199 m');
    });

    test('shows kilometres with one decimal from a kilometre up', () {
      expect(formatDistance(1000), '1.0 km');
      expect(formatDistance(3400), '3.4 km');
      expect(formatDistance(11600), '11.6 km');
    });

    test('never shows a negative distance', () {
      expect(formatDistance(-5), '0 m');
    });
  });
}
