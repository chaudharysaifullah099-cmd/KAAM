import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Explicit local-demo Firebase emulator wiring.
///
/// This is for local demo/testing ONLY. It must never be enabled in release
/// builds and must never point at production data. The app still initializes
/// Firebase using the normal project options, but Auth/Firestore/Functions calls
/// are routed to local emulators when enabled.
class FirebaseEmulatorConfig {
  static const bool useEmulators = bool.fromEnvironment(
    'USE_FIREBASE_EMULATORS',
    defaultValue: false,
  );

  /// Emulator host from the Flutter app's perspective.
  /// - Windows/macOS/Linux desktop/web: localhost
  /// - Android emulator: 10.0.2.2 (pass --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2)
  /// - Physical device: your machine's LAN IP
  static const String host = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: 'localhost',
  );

  static const int authPort = int.fromEnvironment('FIREBASE_AUTH_EMULATOR_PORT', defaultValue: 9099);
  static const int firestorePort = int.fromEnvironment('FIREBASE_FIRESTORE_EMULATOR_PORT', defaultValue: 8080);
  static const int functionsPort = int.fromEnvironment('FIREBASE_FUNCTIONS_EMULATOR_PORT', defaultValue: 5001);

  /// Expected Firebase project ID for the local demo/test environment.
  /// This is NOT a production data target; emulators are local.
  static const String demoProjectId = 'kaam-efa04-rules-test';

  static bool _configured = false;

  static void ensureSafeToUse() {
    if (!useEmulators) return;
    if (kReleaseMode) {
      throw StateError(
        'USE_FIREBASE_EMULATORS=true is not allowed in release builds. '
        'Local Firebase emulators are for debug/demo use only.',
      );
    }
  }

  static Future<void> configureIfEnabled() async {
    ensureSafeToUse();
    if (!useEmulators || _configured) return;

    // Safety guard: emulator mode is debug/profile-only and explicit.
    // We still refuse obviously unsafe release usage above.
    FirebaseFirestore.instance.useFirestoreEmulator(host, firestorePort);
    await FirebaseAuth.instance.useAuthEmulator(host, authPort);
    FirebaseFunctions.instance.useFunctionsEmulator(host, functionsPort);

    _configured = true;
    debugPrint(
      '[KAAM Demo] Firebase emulators ENABLED (local demo only). '
      'host=$host auth=$authPort firestore=$firestorePort functions=$functionsPort '
      'demoProjectId=$demoProjectId',
    );
  }

  /// Builds demo Firebase options by reusing the platform's existing app
  /// identifiers and swapping only the project identity to the local demo/test
  /// project. This avoids using production project data while keeping Firebase
  /// initialization compatible across platforms.
  static FirebaseOptions demoOptionsFor(FirebaseOptions base) {
    return FirebaseOptions(
      apiKey: base.apiKey,
      appId: base.appId,
      messagingSenderId: base.messagingSenderId,
      projectId: demoProjectId,
      authDomain: '$demoProjectId.firebaseapp.com',
      storageBucket: '$demoProjectId.firebasestorage.app',
      measurementId: base.measurementId,
      iosBundleId: base.iosBundleId,
      iosClientId: base.iosClientId,
      androidClientId: base.androidClientId,
      databaseURL: base.databaseURL,
      deepLinkURLScheme: base.deepLinkURLScheme,
      appGroupId: base.appGroupId,
    );
  }

  static String describe() {
    if (!useEmulators) return 'Firebase emulators: disabled';
    return 'Firebase emulators: ENABLED host=$host auth=$authPort firestore=$firestorePort functions=$functionsPort project=$demoProjectId';
  }
}
