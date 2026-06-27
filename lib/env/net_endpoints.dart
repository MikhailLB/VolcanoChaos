import '../cipher/chaos_cipher.dart';

// ===================================================================
// net_endpoints — Obfuscated server endpoints
// ===================================================================
// All host/path fragments live as wrapped byte tables emitted by
// `tool/build_chaos_codec.dart`. The plaintext never appears in the
// binary's strings table, which keeps the affiliate origin out of
// static analysis dumps.
//
// To rotate any value:
//   1. Edit the source string in tool/build_chaos_codec.dart.
//   2. Run `dart run tool/build_chaos_codec.dart`.
//   3. Replace the matching `_b...` list below with the new emission.
// ===================================================================

const List<int> _bConfigHost = <int>[
  0xa5, 0x8f, 0x81, 0x3a, 0x2d, 0x4b, 0x09, 0x48, 0x11, 0x79, 0xad, 0xb8,
  0x83, 0xc6, 0xa1, 0x00, 0x2b, 0xf2, 0xef, 0x6f, 0x12, 0xac, 0xc2, 0xd1,
  0xa0,
];

const List<int> _bConfigPath = <int>[
  0xe2, 0x98, 0x9a, 0x24, 0x38, 0x18, 0x41, 0x49, 0x17, 0x7e, 0xb1,
];

const List<int> _bGcdHost = <int>[
  0xa5, 0x8f, 0x81, 0x3a, 0x2d, 0x4b, 0x09, 0x48, 0x00, 0x75, 0xa5, 0xa7,
  0x84, 0xcc, 0xe1, 0x0e, 0x38, 0xea, 0xfd, 0x66, 0x0d, 0xfb, 0xc4, 0xcc,
  0xe3, 0x98, 0x9a, 0x27,
];

const List<int> _bGcdPath = <int>[
  0xe2, 0x92, 0x9b, 0x39, 0x2a, 0x10, 0x4a, 0x0b, 0x38, 0x72, 0xa0, 0xa0,
  0x81, 0x88, 0xb9, 0x5b, 0x66, 0xaa, 0xa1,
];

/// Resolves the full POST endpoint that returns `{ok, url, expires, message}`.
String chaosConfigEndpoint() => '${unwrap(_bConfigHost)}${unwrap(_bConfigPath)}';

/// Builds the GCD attribution-refresh URL used when AppsFlyer first
/// hands us a false `Organic` status.
String chaosGcdEndpoint(String appId, String deviceUid) {
  final base = '${unwrap(_bGcdHost)}${unwrap(_bGcdPath)}';
  return '$base$appId?device_id=$deviceUid';
}
