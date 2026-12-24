
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'auth/auth_service.dart';
import 'database/database_service.dart';
import 'database/firestore_database_service.dart';
import 'firebase_options.dart';
import 'notifications/push_notification_service.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'welcome_screens/get_started_screen.dart';
import 'welcome_screens/splash_screen.dart';
import 'widgets/widgets.dart';

/// Global key so Firestore/auth errors can surface as snackbars from anywhere.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await ThemeController.instance.load();

  // Single Firebase initialization. Do NOT call Firebase.initializeApp again.
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // FCM background handler (no-op until device/FCM is fully configured).
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Initialize Google Sign-In BEFORE anything that needs an authenticated user.
  await AuthService.instance.initialize();

  final databaseService = FirestoreDatabaseService();
  DatabaseService.instance = databaseService;
  // Surface friendly Firestore errors as toasts (technical detail is logged in
  // debug mode only).
  databaseService.onFirestoreError = showGlobalToast;
  // Only reached after Firebase.initializeApp; Firestore ops additionally wait
  // for an authenticated user inside FirestoreDatabaseService.
  await databaseService.initialize();

  // Best-effort FCM setup; does not block app startup.
  await PushNotificationService.instance.initialize();

  runApp(const KaamApp());
}

/// Shows a friendly toast via the app-level [ScaffoldMessenger]. Safe to call
/// when no context is available. Never prints raw exceptions.
void showGlobalToast(String message) {
  final messenger = scaffoldMessengerKey.currentState;
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message, style: TextStyle(fontSize: 13, color: kDark)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: kCard,
      duration: const Duration(seconds: 3),
    ),
  );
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
          scaffoldMessengerKey: scaffoldMessengerKey,
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: ThemeController.instance.mode,
          home: const SplashScreen(
            next: GetStartedScreen(),
          ),
        ),
      ),
    );
  }
}
