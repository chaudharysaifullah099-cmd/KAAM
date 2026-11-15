import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'welcome_screens/get_started_screen.dart';
import 'welcome_screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  runApp(const KaamApp());
}

class KaamApp extends StatelessWidget {
  const KaamApp({super.key});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return AnimatedBuilder(
      animation: ThemeController.instance,
      builder: (context, _) => KaamThemeScope(
        controller: ThemeController.instance,
        child: MaterialApp(
          title: 'Kaam',
          debugShowCheckedModeBanner: false,
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: ThemeController.instance.mode,
          home: const SplashScreen(next: GetStartedScreen()),
        ),
      ),
    );
  }
}
