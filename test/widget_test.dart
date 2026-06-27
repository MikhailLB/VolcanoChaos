import 'package:flutter_test/flutter_test.dart';

import 'package:volcano_chaos/dto/chaos_route_mode.dart';

void main() {
  test('ChaosRouteMode round-trips through string serialisation', () {
    expect(
      ChaosRouteMode.parse(ChaosRouteMode.portal.serialise()),
      ChaosRouteMode.portal,
    );
    expect(
      ChaosRouteMode.parse(ChaosRouteMode.native.serialise()),
      ChaosRouteMode.native,
    );
    expect(
      ChaosRouteMode.parse(ChaosRouteMode.fresh.serialise()),
      ChaosRouteMode.fresh,
    );
    expect(ChaosRouteMode.parse(null), ChaosRouteMode.fresh);
    expect(ChaosRouteMode.parse('garbage'), ChaosRouteMode.fresh);
  });
}
