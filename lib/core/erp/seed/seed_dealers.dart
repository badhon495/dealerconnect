/// Raw SAP-shaped dealer master records served by `FakeErpApi`.
///
/// Field names are real SAP Customer Master fields and must stay in the mock
/// payload so the DTO mappers parse realistic data:
/// - `KUNNR`: customer number (10-digit, zero-padded)
/// - `NAME1`: dealer name
/// - `ORT01`: city / area
/// - `KLIMK`: credit limit, decimal string in taka
/// - `SKFOR`: open receivables, decimal string in taka
/// - `ZZLAT` / `ZZLNG`: custom Z-fields with GPS coordinates as strings
///
/// Dealers `0000100023` (97.5% utilised), `0000100028` (95.0% utilised) and
/// `0000100030` (95.0% utilised) sit within ~5% of their credit limit so the
/// credit-limit rejection flow can be demonstrated with a small order.
const List<Map<String, Object?>> seedDealers = <Map<String, Object?>>[
  <String, Object?>{
    'KUNNR': '0000100023',
    'NAME1': 'Rahman Paint House',
    'ORT01': 'Uttara',
    'KLIMK': '500000.00',
    'SKFOR': '487500.00',
    'ZZLAT': '23.8759',
    'ZZLNG': '90.3795',
  },
  <String, Object?>{
    'KUNNR': '0000100024',
    'NAME1': 'Mirpur Paint Palace',
    'ORT01': 'Mirpur',
    'KLIMK': '600000.00',
    'SKFOR': '210000.00',
    'ZZLAT': '23.8223',
    'ZZLNG': '90.3654',
  },
  <String, Object?>{
    'KUNNR': '0000100025',
    'NAME1': 'Dhanmondi Colour Hub',
    'ORT01': 'Dhanmondi',
    'KLIMK': '450000.00',
    'SKFOR': '90000.00',
    'ZZLAT': '23.7461',
    'ZZLNG': '90.3742',
  },
  <String, Object?>{
    'KUNNR': '0000100026',
    'NAME1': 'Gulshan Decor Studio',
    'ORT01': 'Gulshan',
    'KLIMK': '800000.00',
    'SKFOR': '301000.00',
    'ZZLAT': '23.7806',
    'ZZLNG': '90.4155',
  },
  <String, Object?>{
    'KUNNR': '0000100027',
    'NAME1': 'Mohammadpur Paint Bitan',
    'ORT01': 'Mohammadpur',
    'KLIMK': '350000.00',
    'SKFOR': '175000.00',
    'ZZLAT': '23.7630',
    'ZZLNG': '90.3600',
  },
  <String, Object?>{
    'KUNNR': '0000100028',
    'NAME1': 'Badda Hardware & Paints',
    'ORT01': 'Badda',
    'KLIMK': '400000.00',
    'SKFOR': '380000.00',
    'ZZLAT': '23.7800',
    'ZZLNG': '90.4260',
  },
  <String, Object?>{
    'KUNNR': '0000100029',
    'NAME1': 'Jatrabari Paint Depot',
    'ORT01': 'Jatrabari',
    'KLIMK': '550000.00',
    'SKFOR': '140000.00',
    'ZZLAT': '23.7104',
    'ZZLNG': '90.4340',
  },
  <String, Object?>{
    'KUNNR': '0000100030',
    'NAME1': 'Savar Colour Corner',
    'ORT01': 'Savar',
    'KLIMK': '300000.00',
    'SKFOR': '285000.00',
    'ZZLAT': '23.8583',
    'ZZLNG': '90.2667',
  },
  <String, Object?>{
    'KUNNR': '0000100031',
    'NAME1': 'Gazipur Paint Gallery',
    'ORT01': 'Gazipur',
    'KLIMK': '700000.00',
    'SKFOR': '120000.00',
    'ZZLAT': '23.9999',
    'ZZLNG': '90.4203',
  },
  <String, Object?>{
    'KUNNR': '0000100032',
    'NAME1': 'Banani Decor House',
    'ORT01': 'Banani',
    'KLIMK': '900000.00',
    'SKFOR': '410000.00',
    'ZZLAT': '23.7937',
    'ZZLNG': '90.4066',
  },
  <String, Object?>{
    'KUNNR': '0000100033',
    'NAME1': 'Motijheel Paint Traders',
    'ORT01': 'Motijheel',
    'KLIMK': '650000.00',
    'SKFOR': '325000.00',
    'ZZLAT': '23.7330',
    'ZZLNG': '90.4175',
  },
  <String, Object?>{
    'KUNNR': '0000100034',
    'NAME1': 'Tejgaon Colour Mart',
    'ORT01': 'Tejgaon',
    'KLIMK': '480000.00',
    'SKFOR': '60000.00',
    'ZZLAT': '23.7634',
    'ZZLNG': '90.3930',
  },
  <String, Object?>{
    'KUNNR': '0000100035',
    'NAME1': 'Keraniganj Paint Store',
    'ORT01': 'Keraniganj',
    'KLIMK': '250000.00',
    'SKFOR': '110000.00',
    'ZZLAT': '23.6975',
    'ZZLNG': '90.3360',
  },
  <String, Object?>{
    'KUNNR': '0000100036',
    'NAME1': 'Narayanganj Paint Bhandar',
    'ORT01': 'Narayanganj',
    'KLIMK': '520000.00',
    'SKFOR': '260000.00',
    'ZZLAT': '23.6238',
    'ZZLNG': '90.4999',
  },
  <String, Object?>{
    'KUNNR': '0000100037',
    'NAME1': 'Tongi Colour Point',
    'ORT01': 'Tongi',
    'KLIMK': '380000.00',
    'SKFOR': '190000.00',
    'ZZLAT': '23.8915',
    'ZZLNG': '90.4023',
  },
];
