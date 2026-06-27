import '../cipher/chaos_cipher.dart';

// ===================================================================
// ua_fragments — Browser version fragments for the User-Agent string
// ===================================================================
// The browser version numbers appearing in the User-Agent header are
// stored obfuscated, so static dumps of the binary don't hand a
// reviewer a tidy "Chrome/132.0.6834.163 ... 537.36" giveaway.
//
// Re-emit via `dart run tool/build_chaos_codec.dart` whenever the
// fragments are rotated.
// ===================================================================

// chromeFragment = "132.0.6834.163"
const List<int> _bChrome = <int>[
  0xfc, 0xc8, 0xc7, 0x64, 0x6e, 0x5f, 0x10, 0x5f, 0x54, 0x22, 0xef, 0xe5,
  0xd6, 0x94,
];

// webkitFragment = "537.36"
const List<int> _bWebKit = <int>[
  0xf8, 0xc8, 0xc2, 0x64, 0x6d, 0x47,
];

String chaosChromeFragment() => unwrap(_bChrome);

String chaosWebKitFragment() => unwrap(_bWebKit);
