/// Wraps a list of entities in the SAP Gateway OData v2 collection envelope.
///
/// Produces `{"d": {"results": [...]}}`, the shape a real Gateway service
/// returns for `GET /.../DealerSet`.
Map<String, Object?> wrapList(List<Map<String, Object?>> results) {
  return <String, Object?>{
    'd': <String, Object?>{'results': results},
  };
}

/// Wraps a single entity in the SAP Gateway OData v2 entity envelope.
///
/// Produces `{"d": {...}}`, the shape returned by a single-entity `GET`/`POST`.
Map<String, Object?> wrapEntity(Map<String, Object?> entity) {
  return <String, Object?>{'d': Map<String, Object?>.from(entity)};
}

/// Extracts the entity list from an OData v2 collection envelope.
///
/// Throws [FormatException] when the payload is not
/// `{"d": {"results": [ {...}, ... ]}}`.
List<Map<String, Object?>> unwrapList(Object? json) {
  final root = _stringKeyedMap(json, 'OData collection');
  final payload = _stringKeyedMap(root['d'], 'OData "d" payload');
  final results = payload['results'];
  if (results is! List) {
    throw FormatException(
      'OData collection is missing a "d.results" list: $json',
    );
  }
  return results
      .map((item) => _stringKeyedMap(item, 'OData result entry'))
      .toList(growable: false);
}

/// Extracts a single entity map from an OData v2 entity envelope.
///
/// Throws [FormatException] when the payload is not `{"d": {...}}`.
Map<String, Object?> unwrapEntity(Object? json) {
  final root = _stringKeyedMap(json, 'OData entity');
  return _stringKeyedMap(root['d'], 'OData "d" payload');
}

/// Parses a SAP decimal amount string in taka into integer paisa.
///
/// Accepts plain decimals such as `1234.5`, `1234.50`, `-10.00` and
/// surrounding whitespace (` 12 `). Throws [FormatException] otherwise.
int parseSapAmountToPaisa(String raw) {
  final trimmed = raw.trim();
  final match = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
  if (match == null) {
    throw FormatException('Invalid SAP amount string: "$raw"');
  }
  final negative = match.group(1) == '-';
  final rupees = int.parse(match.group(2)!);
  final fraction = match.group(3) ?? '';
  final paisa =
      rupees * 100 +
      (fraction.isEmpty ? 0 : int.parse(fraction.padRight(2, '0')));
  return negative ? -paisa : paisa;
}

/// Formats integer paisa as a SAP decimal amount string in taka (`1234.50`).
///
/// Unlike the UI formatter this uses no thousands separators or currency
/// symbol, matching the format SAP Gateway expects and returns.
String formatPaisaAsSapAmount(int paisa) {
  final sign = paisa < 0 ? '-' : '';
  final absolute = paisa.abs();
  final rupees = absolute ~/ 100;
  final cents = absolute % 100;
  return '$sign$rupees.${cents.toString().padLeft(2, '0')}';
}

Map<String, Object?> _stringKeyedMap(Object? value, String context) {
  if (value is! Map) {
    throw FormatException('$context must be a JSON object, got: $value');
  }
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) {
      throw FormatException('$context contains a non-string key: $key');
    }
    result[key] = entry.value;
  }
  return result;
}
