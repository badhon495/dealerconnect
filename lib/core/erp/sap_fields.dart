import 'odata.dart';

/// Reads a required SAP text field, trimmed, and throws [FormatException] when
/// it is missing, blank or not text.
///
/// Shared by the DTOs so every feature treats a broken master record the same
/// way: fail loudly rather than insert an empty key.
String sapRequiredText(Object? value, String field) {
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
  } else if (value is num) {
    // Some SAP services return numeric keys (e.g. KUNNR) as JSON numbers.
    return value.toString();
  }
  throw FormatException('Missing required SAP field "$field": $value');
}

/// Reads an optional SAP text field, trimmed; missing or blank becomes null.
String? sapOptionalText(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  if (value is num) {
    return value.toString();
  }
  return null;
}

/// Reads a SAP decimal amount in taka (string or number) as integer paisa.
///
/// A missing or blank amount is 0 because SAP omits zero-valued fields; a
/// non-empty value that is not a decimal is a [FormatException] because
/// silently treating it as 0 would corrupt balances.
int sapAmountPaisa(Object? value, String field) {
  if (value == null) {
    return 0;
  }
  if (value is num) {
    if (!value.isFinite) {
      throw FormatException('Invalid SAP amount in "$field": $value');
    }
    return (value * 100).round();
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return 0;
    }
    try {
      return parseSapAmountToPaisa(trimmed);
    } on FormatException {
      throw FormatException('Invalid SAP amount in "$field": "$value"');
    }
  }
  throw FormatException('Invalid SAP amount in "$field": $value');
}

/// Reads a SAP GPS coordinate (string or number); missing or unparsable is null.
///
/// Coordinates are decoration for the geofence demo, so a bad value must not
/// block the dealer list from loading.
double? sapCoordinate(Object? value) {
  if (value is num) {
    return value.isFinite ? value.toDouble() : null;
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final parsed = double.tryParse(trimmed);
    return parsed != null && parsed.isFinite ? parsed : null;
  }
  return null;
}

/// Reads unrestricted stock (`LABST`, e.g. "120.000") as whole packs.
///
/// Missing or unparsable is null ("unknown"), never 0, so a bad value cannot
/// make a product look sold out. SAP can report negative stock; that is 0.
int? sapStock(Object? value) {
  final parsed = double.tryParse(sapOptionalText(value) ?? '');
  if (parsed == null || !parsed.isFinite) {
    return null;
  }
  return parsed < 0 ? 0 : parsed.floor();
}
