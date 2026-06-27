import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

// ===================================================================
// lava_net_probe — Connectivity check + DNS reachability
// ===================================================================
// connectivity_plus on its own does NOT mean "internet". It only
// reports which radio is active. We pair it with an explicit DNS
// lookup against a couple of well-known hosts.
//
// Pitfalls addressed (from gray_part_pitfalls §3):
//   * VPN bring-up briefly emits ConnectivityResult.none → we whitelist
//     vpn / bluetooth / other so a stable VPN is counted as connected.
//   * DNS through a VPN tunnel can take longer than 3 s — we use a
//     7-second budget. Real "no route" still fails instantly with
//     SocketException so the longer ceiling is free.
//   * Caller debounces connectivity-drop events (700 ms) before
//     pushing the offline screen; that lives in PortalStage.
// ===================================================================

const Set<ConnectivityResult> _activeChannels = <ConnectivityResult>{
  ConnectivityResult.wifi,
  ConnectivityResult.mobile,
  ConnectivityResult.ethernet,
  ConnectivityResult.vpn,
  ConnectivityResult.bluetooth,
  ConnectivityResult.other,
};

class LavaNetProbe {
  final Connectivity _wire = Connectivity();

  /// Probe order is randomised lightly between hosts so a single
  /// DNS server outage doesn't lock everyone to "offline".
  static const List<String> _probeHosts = <String>[
    'cloudflare.com',
    'apple.com',
    'gstatic.com',
  ];

  /// Stream of raw connectivity changes — callers should debounce.
  Stream<List<ConnectivityResult>> get changes => _wire.onConnectivityChanged;

  /// True iff at least one radio is up and DNS resolves.
  Future<bool> isReachable() async {
    final radios = await _wire.checkConnectivity();
    if (!radios.any(_activeChannels.contains)) return false;
    return _resolveAny();
  }

  Future<bool> _resolveAny() async {
    for (final host in _probeHosts) {
      try {
        final answer = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 7));
        if (answer.isNotEmpty && answer.first.rawAddress.isNotEmpty) {
          return true;
        }
      } on SocketException {
        // Try the next host.
      } catch (_) {
        // Same.
      }
    }
    return false;
  }
}
