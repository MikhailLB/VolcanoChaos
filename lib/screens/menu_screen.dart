import 'package:flutter/material.dart';

import '../utils/constants.dart';
import '../widgets/lava_button.dart';
import 'level_select_screen.dart';
import 'webview_screen.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  static const String privacyPolicyUrl =
      'https://vollcanochaos.com/privacy-policy.html';
  static const String supportUrl = 'https://vollcanochaos.com/support.html';

  void _openWebView(BuildContext context, String title, String url) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WebViewScreen(title: title, url: url),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(AssetPaths.bg, fit: BoxFit.cover),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.0),
                  Colors.black.withValues(alpha: 0.55),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Image.asset(
                        AssetPaths.gameName,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        LavaButton(
                          label: 'PLAY',
                          icon: Icons.play_arrow_rounded,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const LevelSelectScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            LavaButton(
                              label: 'PRIVACY',
                              icon: Icons.privacy_tip_outlined,
                              width: 160,
                              height: 50,
                              small: true,
                              onPressed: () => _openWebView(
                                context,
                                'Privacy Policy',
                                privacyPolicyUrl,
                              ),
                            ),
                            const SizedBox(width: 12),
                            LavaButton(
                              label: 'SUPPORT',
                              icon: Icons.support_agent,
                              width: 160,
                              height: 50,
                              small: true,
                              onPressed: () => _openWebView(
                                context,
                                'Support',
                                supportUrl,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Sort the minerals before chaos takes over!',
                      style: TextStyle(
                        color: GameColors.textLight,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        shadows: [
                          Shadow(color: Colors.black, blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
