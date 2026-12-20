import 'package:drift/drift.dart' show Value;

import '../../../core/db/app_database.dart' as db;
import '../../../core/erp/sap_fields.dart';
import '../domain/dealer.dart';

/// SAP-shaped dealer record (`KUNNR`, `NAME1`, ...) and its mappings.
///
/// Kept separate from [Dealer] on purpose: SAP field names stay in the data
/// layer and the rest of the app only ever sees readable names.
class DealerDto {
  /// Creates a DTO with values already normalised to domain units.
  const DealerDto({
    required this.dealerId,
    required this.name,
    this.area,
    this.lat,
    this.lng,
    required this.creditLimitPaisa,
    required this.outstandingPaisa,
  });

  /// Maps one Gateway customer record.
  ///
  /// `KUNNR` and `NAME1` are required ([FormatException] otherwise); amounts
  /// default to 0 and coordinates to null when SAP omits or blanks them.
  factory DealerDto.fromSap(Map<String, Object?> sap) {
    final dealerId = sapRequiredText(sap['KUNNR'], 'KUNNR');
    return DealerDto(
      dealerId: dealerId,
      name: sapRequiredText(sap['NAME1'], 'NAME1'),
      area: sapOptionalText(sap['ORT01']),
      lat: sapCoordinate(sap['ZZLAT']),
      lng: sapCoordinate(sap['ZZLNG']),
      creditLimitPaisa: sapAmountPaisa(sap['KLIMK'], 'KLIMK'),
      outstandingPaisa: sapAmountPaisa(sap['SKFOR'], 'SKFOR'),
    );
  }

  /// SAP customer number (`KUNNR`), trimmed.
  final String dealerId;

  /// Dealer name (`NAME1`), trimmed.
  final String name;

  /// City / area (`ORT01`); null when missing or blank.
  final String? area;

  /// Latitude (`ZZLAT`); null when missing or unparsable.
  final double? lat;

  /// Longitude (`ZZLNG`); null when missing or unparsable.
  final double? lng;

  /// Credit limit (`KLIMK`) in paisa.
  final int creditLimitPaisa;

  /// Open receivables (`SKFOR`) in paisa.
  final int outstandingPaisa;

  /// Converts to the model the UI and repositories use.
  Dealer toDomain() {
    return Dealer(
      dealerId: dealerId,
      name: name,
      area: area,
      lat: lat,
      lng: lng,
      creditLimitPaisa: creditLimitPaisa,
      outstandingPaisa: outstandingPaisa,
    );
  }

  /// Builds the `dealers` row written by a pull, stamped with [updatedAt].
  db.DealersCompanion toCompanion({required DateTime updatedAt}) {
    return db.DealersCompanion.insert(
      id: dealerId,
      name: name,
      area: Value(area),
      lat: Value(lat),
      lng: Value(lng),
      creditLimitPaisa: creditLimitPaisa,
      outstandingPaisa: outstandingPaisa,
      updatedAt: updatedAt,
    );
  }
}

/// Maps a stored `dealers` row back to the domain model.
Dealer dealerFromRow(db.Dealer row) {
  return Dealer(
    dealerId: row.id,
    name: row.name,
    area: row.area,
    lat: row.lat,
    lng: row.lng,
    creditLimitPaisa: row.creditLimitPaisa,
    outstandingPaisa: row.outstandingPaisa,
  );
}
