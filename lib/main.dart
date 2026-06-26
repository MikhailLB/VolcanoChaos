import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/splash_screen.dart';
import 'services/progress_service.dart';
import 'utils/constants.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ProgressService.instance.init();
  // Splash разрешает все ориентации; после него фиксируем только портрет.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge, overlays: []);
  runApp(const VolcanoChaosApp());
}

class VolcanoChaosApp extends StatelessWidget {
  const VolcanoChaosApp({super.key});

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
      home: const SplashScreen(),
    );
  }
}
