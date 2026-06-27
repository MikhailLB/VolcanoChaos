import 'dart:typed_data';

// =================================================================
// chaos_cipher — XOR-style obfuscator for sensitive strings
// =================================================================
// Sensitive constants (config endpoint, AppsFlyer key, Firebase
// project number, browser version fragments) live inside the binary
// as opaque byte tables. At runtime they are mixed against a key
// stream derived from a project-specific seed phrase, so plaintext
// never appears in the APK strings table.
//
// To rotate the seed for a new project:
//   1. Pick a fresh ASCII phrase (6–12 chars) below.
//   2. Replace _seedBytes with the new ASCII values.
//   3. Re-run `dart run tool/build_chaos_codec.dart`.
//   4. Paste the freshly emitted lists into env/*.dart files.
// =================================================================

// ASCII bytes for "vkrater7" — change per project, NEVER reuse.
const List<int> _seedBytes = <int>[0x76, 0x6B, 0x72, 0x61, 0x74, 0x65, 0x72, 0x37];

// Key length is intentionally not 16. Using a non-standard width
// further differentiates this binary from sibling templates.
const int _streamLen = 24;

Uint8List _buildStream() {
  if (_seedBytes.isEmpty) return Uint8List(_streamLen);

  // 32-bit Murmur-style mixer over the seed bytes.
  var h = 0x9E3779B1;
  for (final b in _seedBytes) {
    h = (h ^ b) & 0xFFFFFFFF;
    h = (h * 0x85EBCA6B) & 0xFFFFFFFF;
    h = (h ^ (h >> 13)) & 0xFFFFFFFF;
  }
  h = (h ^ (h >> 16)) & 0xFFFFFFFF;

  final stream = Uint8List(_streamLen);
  var state = h == 0 ? 0xDEADBEEF : h;
  for (var i = 0; i < _streamLen; i++) {
    // xorshift32 — small, fast, very different from a textbook LCG.
    state ^= (state << 13) & 0xFFFFFFFF;
    state ^= (state >> 17) & 0xFFFFFFFF;
    state ^= (state << 5) & 0xFFFFFFFF;
    state &= 0xFFFFFFFF;
    stream[i] = (state ^ _seedBytes[i % _seedBytes.length]) & 0xFF;
  }
  return stream;
}

final Uint8List _stream = _buildStream();

/// Decodes an obfuscated byte list back to its plaintext string.
/// Returns an empty string when [encoded] is empty (placeholder).
String unwrap(List<int> encoded) {
  if (encoded.isEmpty) return '';
  final out = Uint8List(encoded.length);
  for (var i = 0; i < encoded.length; i++) {
    out[i] = encoded[i] ^ _stream[i % _stream.length];
  }
  return String.fromCharCodes(out);
}

/// Encodes [plain] into the obfuscated representation read by [unwrap].
/// Exposed publicly so the build-time tool in `tool/` can produce
/// the byte arrays we paste into env/*.dart.
List<int> wrap(String plain) {
  final bytes = plain.codeUnits;
  final out = List<int>.filled(bytes.length, 0);
  for (var i = 0; i < bytes.length; i++) {
    out[i] = bytes[i] ^ _stream[i % _stream.length];
  }
  return out;
}
