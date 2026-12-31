
import 'package:flutter/foundation.dart' show debugPrint, defaultTargetPlatform, kDebugMode, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'auth/auth_service.dart';
import 'database/database_service.dart';
import 'database/firestore_database_service.dart';
import 'firebase_options.dart';
import 'firebase_environment.dart';
import 'firebase_emulator_config.dart';
import 'notifications/push_notification_service.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'welcome_screens/get_started_screen.dart';
import 'welcome_screens/splash_screen.dart';
import 'widgets/widgets.dart';

/// Global key so Firestore/auth errors can surface as snackbars from anywhere.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> _activateAppCheckSafely() async {
  const webSiteKey = String.fromEnvironment('APP_CHECK_WEB_SITE_KEY');
  try {
    if (kDebugMode) {
      // Debug-only providers. Debug tokens must be managed in Firebase Console/local
      // dev environment and must NEVER be committed to source.
      if (kIsWeb) {
        if (webSiteKey.isNotEmpty) {
          await FirebaseAppCheck.instance.activate(
            providerWeb: ReCaptchaV3Provider(webSiteKey),
          );
        }
        // Web debug without a site key is skipped to avoid hardcoding secrets.
        return;
      }
      await FirebaseAppCheck.instance.activate(
        providerAndroid: const AndroidDebugProvider(),
        providerApple: const AppleDebugProvider(),
      );
      return;
    }

    // Release/profile: use production providers. No debug providers here.
    if (kIsWeb) {
      if (webSiteKey.isEmpty) {
        // Do not silently disable security on supported platforms by claiming active.
        // Missing key means App Check cannot be activated for web release.
        debugPrint('[KAAM AppCheck] Web release App Check not activated: APP_CHECK_WEB_SITE_KEY missing.');
        return;
      }
      await FirebaseAppCheck.instance.activate(
        providerWeb: ReCaptchaV3Provider(webSiteKey),
      );
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: const AndroidPlayIntegrityProvider(),
        providerApple: const AppleAppAttestProvider(),
      );
      return;
    }

    // Unsupported desktop platforms: no App Check activation; do not claim enforcement.
    debugPrint('[KAAM AppCheck] No supported App Check provider configured for this platform.');
  } catch (e) {
    // Non-fatal for local/dev; production rollout must verify activation before enforcement.
    debugPrint('[KAAM AppCheck] Activation skipped/failed: $e');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await ThemeController.instance.load();

  // Single Firebase initialization. Do NOT call Firebase.initializeApp again.
  // Environment selection: KAAM_ENV=prod (default) | staging.
  // Staging fails closed if staging options are not configured.
  FirebaseEmulatorConfig.ensureSafeToUse();
  final firebaseOptions = FirebaseEmulatorConfig.useEmulators
      ? FirebaseEmulatorConfig.demoOptionsFor(DefaultFirebaseOptions.currentPlatform)
      : DefaultFirebaseOptions.currentPlatform;
  debugPrint(
    '[KAAM Firebase] Environment: ${FirebaseEnvironment.name} '
    '(demoEmulators=${FirebaseEmulatorConfig.useEmulators}, project=${firebaseOptions.projectId})',
  );
  await Firebase.initializeApp(options: firebaseOptions);

  // Explicit local demo/testing only: route Auth/Firestore/Functions to Firebase
  // emulators when USE_FIREBASE_EMULATORS=true. Blocked in release builds.
  // This does NOT use production Firebase data when enabled.
  await FirebaseEmulatorConfig.configureIfEnabled();
  debugPrint('[KAAM Firebase] ${FirebaseEmulatorConfig.describe()}');

  // App Check: debug providers in debug builds only. Production providers are
  // configured for supported platforms, but enforcement is NOT enabled here.
  // Web release requires --dart-define=APP_CHECK_WEB_SITE_KEY=<reCAPTCHA v3/Enterprise site key>.
  // Do NOT commit debug tokens. Do NOT enable Firebase Console enforcement until monitored.
  await _activateAppCheckSafely();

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
  PushNotificationService.instance.onForegroundMessage = (title, body, _) {
    showGlobalToast(body.isEmpty ? title : '$title: $body');
  };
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
