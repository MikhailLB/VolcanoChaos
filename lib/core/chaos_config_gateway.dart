import 'dart:convert';

import '../dto/config_verdict.dart';
import '../env/chaos_facade.dart';
import 'chaos_vault.dart';
import 'magma_http_fleet.dart';

// ===================================================================
// chaos_config_gateway — POST attribution body, parse verdict
// ===================================================================
// One method, one HTTP call. The endpoint either tells us to render
// the portal (returns `ok=true`, `url`, `expires`) or that the user
// is organic (`ok=false`). Errors and timeouts fall through to the
// saved URL — better to show the last good URL than nothing.
// ===================================================================

class ChaosConfigGateway {
  final ChaosVault _vault;
  const ChaosConfigGateway(this._vault);

  Future<ConfigVerdict> ask(Map<String, dynamic> body) async {
    final endpoint = ChaosFacade.configEndpoint;
    if (endpoint.isEmpty) {
      return ConfigVerdict.failure('endpoint missing');
    }

    try {
      final res = await magmaHttpFleet
          .post(
            Uri.parse(endpoint),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode != 200) {
        return ConfigVerdict.failure('http ${res.statusCode}');
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return ConfigVerdict.failure('malformed json');
      }

      final verdict = ConfigVerdict.fromJson(decoded);
      if (verdict.hasUrl) {
        await _vault.writePortalUrl(verdict.portalUrl!);
        if (verdict.expiresEpochSeconds != null) {
          await _vault.writePortalExpires(verdict.expiresEpochSeconds!);
        }
      }
      return verdict;
    } catch (error) {
      return ConfigVerdict.failure(error.toString());
    }
  }
}
