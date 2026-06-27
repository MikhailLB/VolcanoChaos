// ignore_for_file: avoid_relative_lib_imports, avoid_print

// =================================================================
// build_chaos_codec — generates the byte tables we embed in env/*.dart
// =================================================================
// Run with:
//
//   dart run tool/build_chaos_codec.dart
//
// then copy each printed list into the matching env file.
//
// ⚠️ Use ONLY `dart run`. Do not encode through PowerShell foreach
// pipelines — on Windows they overflow at 32 bit and silently produce
// wrong bytes (manifests as `FormatException: Invalid HTTP header
// field value` at runtime).
// =================================================================

import '../lib/cipher/chaos_cipher.dart';

void main() {
  // ── Sensitive values fed to the cipher. The plaintext is destroyed
  // here at build time and only the wrapped lists end up in source.

  const configEndpointHost = 'https://vollcanochaos.com';
  const configEndpointPath = '/config.php';

  const appsFlyerDevKey = 'KHPLAMhNyqqG9kh5atmhNU';
  const firebaseSenderId = '1038163769655';

  const gcdHost = 'https://gcdsdk.appsflyer.com';
  const gcdPath = '/install_data/v4.0/';

  // Browser version fragments injected into the User-Agent so the
  // ApplyWebKit suffix stays stable across sessions on the same build.
  const chromeFragment = '132.0.6834.163';
  const webkitFragment = '537.36';

  _emit('configEndpointHost', configEndpointHost);
  _emit('configEndpointPath', configEndpointPath);
  _emit('appsFlyerDevKey', appsFlyerDevKey);
  _emit('firebaseSenderId', firebaseSenderId);
  _emit('gcdHost', gcdHost);
  _emit('gcdPath', gcdPath);
  _emit('chromeFragment', chromeFragment);
  _emit('webkitFragment', webkitFragment);
}

void _emit(String name, String value) {
  final wrapped = wrap(value);
  final body = wrapped.map((b) => '0x${b.toRadixString(16).padLeft(2, '0')}').join(', ');
  print('// $name = "$value"');
  print('const List<int> _b$name = <int>[$body];');
  print('');
}
