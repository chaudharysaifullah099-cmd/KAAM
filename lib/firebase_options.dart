// Environment-aware Firebase options selector.
// Production remains the default (KAAM_ENV=prod or unset).
// Staging requires explicit KAAM_ENV=staging and real staging config; it fails closed.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

import 'firebase_environment.dart';
import 'firebase_options_prod.dart';

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Production default is preserved. Use:
///   flutter run --dart-define=KAAM_ENV=prod
///   flutter run --dart-define=KAAM_ENV=staging
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => FirebaseEnvironment.currentPlatformOptions;

  // Backward-compatible static accessors (production values).
  static FirebaseOptions get web => ProdFirebaseOptions.web;
  static FirebaseOptions get android => ProdFirebaseOptions.android;
  static FirebaseOptions get ios => ProdFirebaseOptions.ios;
  static FirebaseOptions get macos => ProdFirebaseOptions.macos;
  static FirebaseOptions get windows => ProdFirebaseOptions.windows;
}
