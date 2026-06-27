import '../cipher/chaos_cipher.dart';

// ===================================================================
// attribution_env — Obfuscated AppsFlyer + Firebase credentials
// ===================================================================
// AppsFlyer dev key and Firebase sender id are kept as wrapped byte
// tables so they don't appear as plain strings in the APK.
//
// Both values are currently empty — they will be populated once the
// AppsFlyer/Firebase dashboards are provisioned. Plumbing already
// honours empty values (the SDK initialisers downgrade gracefully).
// ===================================================================

// AppsFlyer Dev Key — wrapped via tool/build_chaos_codec.dart.
const List<int> _bAppsFlyerKey = <int>[
  0x86, 0xb3, 0xa5, 0x06, 0x1f, 0x3c, 0x4e, 0x29, 0x1e, 0x67, 0xb0, 0x93,
  0xd9, 0xcc, 0xa7, 0x5a, 0x29, 0xee, 0xe3, 0x68, 0x2f, 0xd7,
];

// Firebase project number (a.k.a. sender id) — wrapped via the same tool.
const List<int> _bFirebaseSenderId = <int>[
  0xfc, 0xcb, 0xc6, 0x72, 0x6f, 0x47, 0x15, 0x50, 0x51, 0x2f, 0xf7, 0xe1,
  0xd5,
];

String chaosAppsFlyerKey() => unwrap(_bAppsFlyerKey);

String chaosFirebaseSenderId() => unwrap(_bFirebaseSenderId);
