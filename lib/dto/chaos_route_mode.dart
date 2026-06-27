// ===================================================================
// chaos_route_mode — which surface the user gets after splash
// ===================================================================
// Persisted between launches. After the first server verdict the mode
// is "locked": offline users never re-roll into online, even if a
// later launch happens to receive a different verdict.
// ===================================================================

enum ChaosRouteMode {
  /// Server returned ok+url. We render the portal stage (WebView).
  portal,

  /// Server said no, or we never managed to reach the server. We
  /// render the native game and never re-evaluate.
  native,

  /// First launch — no decision recorded yet.
  fresh;

  static const _portalKey = 'rt_portal';
  static const _nativeKey = 'rt_native';
  static const _freshKey = 'rt_fresh';

  static ChaosRouteMode parse(String? raw) {
    switch (raw) {
      case _portalKey:
        return ChaosRouteMode.portal;
      case _nativeKey:
        return ChaosRouteMode.native;
      default:
        return ChaosRouteMode.fresh;
    }
  }

  String serialise() {
    switch (this) {
      case ChaosRouteMode.portal:
        return _portalKey;
      case ChaosRouteMode.native:
        return _nativeKey;
      case ChaosRouteMode.fresh:
        return _freshKey;
    }
  }
}
