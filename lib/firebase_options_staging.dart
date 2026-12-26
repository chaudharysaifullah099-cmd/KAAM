// Staging Firebase options TEMPLATE.
// DO NOT invent or fill real values without explicit owner-provided staging project config.
// This file intentionally fails closed until staging values are configured.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class StagingFirebaseOptions {
  static const String stagingProjectId = String.fromEnvironment('KAAM_STAGING_PROJECT_ID', defaultValue: '');

  static FirebaseOptions get currentPlatform {
    // Fail closed: staging must never fall back to production.
    if (stagingProjectId.isEmpty) {
      throw StateError(
        'KAAM_ENV=staging but staging Firebase options are not configured. '
        'Provide staging project config (FlutterFire-generated staging options / KAAM_STAGING_PROJECT_ID) before running staging. '
        'Production was NOT used.',
      );
    }

    // Values below are intentionally absent. When a real staging Firebase project exists,
    // regenerate this file via FlutterFire CLI for the staging project and replace placeholders.
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError('Staging FirebaseOptions have not been configured for linux.');
      default:
        throw UnsupportedError('Staging FirebaseOptions are not supported for this platform.');
    }
  }

  static FirebaseOptions get _missing => throw StateError(
        'KAAM_ENV=staging selected but staging FirebaseOptions values are not configured for this platform. '
        'Generate lib/firebase_options_staging.dart from the staging Firebase project. Production was NOT used.',
      );

  // Placeholders only. Not real credentials. Accessors throw to fail closed.
  static FirebaseOptions get web => _missing;
  static FirebaseOptions get android => _missing;
  static FirebaseOptions get ios => _missing;
  static FirebaseOptions get macos => _missing;
  static FirebaseOptions get windows => _missing;
}
