import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'core/chaos_config_gateway.dart';
import 'core/chaos_vault.dart';
import 'core/ember_push_pipeline.dart';
import 'core/lava_attribution_engine.dart';
import 'core/lava_net_probe.dart';
import 'core/magma_http_fleet.dart';
import 'portal/eruption_splash_stage.dart';
import 'services/progress_service.dart';
import 'utils/constants.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase has to be ready BEFORE we register the FCM background
  // isolate handler, otherwise the OS-side dispatcher can't find an
  // initialised app when a push arrives while the app is killed.
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e, s) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('[main] Firebase.initializeApp failed: $e\n$s');
    }
  }

  // App Check is intentionally OFF until the production SHA-256 +
  // debug token are wired up in the Firebase Console. With a
  // half-configured App Check the FCM token request silently fails
  // and no notifications ever reach the device.
  if (!kDebugMode) {
    try {
      await FirebaseAppCheck.instance.activate(
        androidProvider: AndroidProvider.playIntegrity,
      );
    } catch (e) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('[main] AppCheck.activate failed: $e');
      }
    }
  }

  // Background handler MUST be registered at top-level scope and
  // before runApp(), otherwise Firebase Messaging can't dispatch
  // pushes that arrive while the app process is dead.
  FirebaseMessaging.onBackgroundMessage(emberBackgroundIsolate);

  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge, overlays: []);

  await ProgressService.instance.init();
  await magmaHttpFleet.warmUp();

  final vault = ChaosVault();
  await vault.awake();

  final netProbe = LavaNetProbe();
  final attribution = LavaAttributionEngine();
  final gateway = ChaosConfigGateway(vault);
  final pipeline = EmberPushPipeline(vault);

  runApp(VolcanoChaosApp(
    vault: vault,
    netProbe: netProbe,
    attribution: attribution,
    gateway: gateway,
    pipeline: pipeline,
  ));
}

class VolcanoChaosApp extends StatelessWidget {
  final ChaosVault vault;
  final LavaNetProbe netProbe;
  final LavaAttributionEngine attribution;
  final ChaosConfigGateway gateway;
  final EmberPushPipeline pipeline;

  const VolcanoChaosApp({
    super.key,
    required this.vault,
    required this.netProbe,
    required this.attribution,
    required this.gateway,
    required this.pipeline,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Volcano Chaos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: GameColors.stoneDark,
        colorScheme: const ColorScheme.dark(
          primary: GameColors.lavaOrange,
          secondary: GameColors.glow,
          surface: GameColors.stoneDark,
        ),
      ),
      home: EruptionSplashStage(
        vault: vault,
        netProbe: netProbe,
        attribution: attribution,
        gateway: gateway,
        pipeline: pipeline,
      ),
    );
  }
}
