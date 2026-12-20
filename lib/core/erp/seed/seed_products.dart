/// Raw SAP-shaped product master records served by `FakeErpApi`.
///
/// Field names are real SAP Material Master fields:
/// - `MATNR`: material number / SKU
/// - `MAKTX`: material description
/// - `MEINS`: base unit of measure (`L`, `KG` or `PC`)
/// - `NETPR`: net price, decimal string in taka
/// - `ZZQR`: custom Z-field carrying the QR payload (equal to `MATNR`)
///
/// All product names are invented; none refer to real paint brands.
const List<Map<String, Object?>> seedProducts = <Map<String, Object?>>[
  <String, Object?>{
    'MATNR': 'DC-EXT-001',
    'MAKTX': 'MonsoonShield Exterior Emulsion 1L',
    'MEINS': 'L',
    'NETPR': '420.00',
    'ZZQR': 'DC-EXT-001',
  },
  <String, Object?>{
    'MATNR': 'DC-EXT-004',
    'MAKTX': 'MonsoonShield Exterior Emulsion 4L',
    'MEINS': 'L',
    'NETPR': '1580.00',
    'ZZQR': 'DC-EXT-004',
  },
  <String, Object?>{
    'MATNR': 'DC-EXT-010',
    'MAKTX': 'MonsoonShield Exterior Emulsion 10L',
    'MEINS': 'L',
    'NETPR': '3750.00',
    'ZZQR': 'DC-EXT-010',
  },
  <String, Object?>{
    'MATNR': 'DC-EXT-020',
    'MAKTX': 'MonsoonShield Exterior Emulsion 20L',
    'MEINS': 'L',
    'NETPR': '7200.00',
    'ZZQR': 'DC-EXT-020',
  },
  <String, Object?>{
    'MATNR': 'DC-INT-001',
    'MAKTX': 'SilkWeave Interior Emulsion 1L',
    'MEINS': 'L',
    'NETPR': '360.00',
    'ZZQR': 'DC-INT-001',
  },
  <String, Object?>{
    'MATNR': 'DC-INT-004',
    'MAKTX': 'SilkWeave Interior Emulsion 4L',
    'MEINS': 'L',
    'NETPR': '1360.00',
    'ZZQR': 'DC-INT-004',
  },
  <String, Object?>{
    'MATNR': 'DC-INT-010',
    'MAKTX': 'SilkWeave Interior Emulsion 10L',
    'MEINS': 'L',
    'NETPR': '3180.00',
    'ZZQR': 'DC-INT-010',
  },
  <String, Object?>{
    'MATNR': 'DC-INT-020',
    'MAKTX': 'SilkWeave Interior Emulsion 20L',
    'MEINS': 'L',
    'NETPR': '6100.00',
    'ZZQR': 'DC-INT-020',
  },
  <String, Object?>{
    'MATNR': 'DC-PRI-001',
    'MAKTX': 'WallPrime Alkali-Resistant Primer 1L',
    'MEINS': 'L',
    'NETPR': '290.00',
    'ZZQR': 'DC-PRI-001',
  },
  <String, Object?>{
    'MATNR': 'DC-PRI-004',
    'MAKTX': 'WallPrime Alkali-Resistant Primer 4L',
    'MEINS': 'L',
    'NETPR': '1080.00',
    'ZZQR': 'DC-PRI-004',
  },
  <String, Object?>{
    'MATNR': 'DC-ENA-001',
    'MAKTX': 'GlossCoat Synthetic Enamel 1L',
    'MEINS': 'L',
    'NETPR': '480.00',
    'ZZQR': 'DC-ENA-001',
  },
  <String, Object?>{
    'MATNR': 'DC-ENA-004',
    'MAKTX': 'GlossCoat Synthetic Enamel 4L',
    'MEINS': 'L',
    'NETPR': '1820.00',
    'ZZQR': 'DC-ENA-004',
  },
  <String, Object?>{
    'MATNR': 'DC-DST-005',
    'MAKTX': 'FreshWall Acrylic Distemper 5KG',
    'MEINS': 'KG',
    'NETPR': '520.00',
    'ZZQR': 'DC-DST-005',
  },
  <String, Object?>{
    'MATNR': 'DC-DST-020',
    'MAKTX': 'FreshWall Acrylic Distemper 20KG',
    'MEINS': 'KG',
    'NETPR': '1850.00',
    'ZZQR': 'DC-DST-020',
  },
  <String, Object?>{
    'MATNR': 'DC-PUT-005',
    'MAKTX': 'SmoothFinish Wall Putty 5KG',
    'MEINS': 'KG',
    'NETPR': '240.00',
    'ZZQR': 'DC-PUT-005',
  },
  <String, Object?>{
    'MATNR': 'DC-PUT-020',
    'MAKTX': 'SmoothFinish Wall Putty 20KG',
    'MEINS': 'KG',
    'NETPR': '860.00',
    'ZZQR': 'DC-PUT-020',
  },
  <String, Object?>{
    'MATNR': 'DC-WDC-001',
    'MAKTX': 'TimberTouch Melamine Wood Finish 1L',
    'MEINS': 'L',
    'NETPR': '690.00',
    'ZZQR': 'DC-WDC-001',
  },
  <String, Object?>{
    'MATNR': 'DC-WPF-004',
    'MAKTX': 'SealTight Elastomeric Roof Guard 4L',
    'MEINS': 'L',
    'NETPR': '1450.00',
    'ZZQR': 'DC-WPF-004',
  },
  <String, Object?>{
    'MATNR': 'DC-THN-001',
    'MAKTX': 'PureBrush Turpentine Thinner 1L',
    'MEINS': 'L',
    'NETPR': '150.00',
    'ZZQR': 'DC-THN-001',
  },
  <String, Object?>{
    'MATNR': 'DC-SPR-001',
    'MAKTX': 'QuickCoat Aerosol Enamel Spray 400ML',
    'MEINS': 'PC',
    'NETPR': '390.00',
    'ZZQR': 'DC-SPR-001',
  },
];
