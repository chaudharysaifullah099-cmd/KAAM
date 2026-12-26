import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

import 'firebase_options_prod.dart';
import 'firebase_options_staging.dart';

enum KaamEnvironment { prod, staging }

class FirebaseEnvironment {
  static const String _raw = String.fromEnvironment('KAAM_ENV', defaultValue: 'prod');

  static KaamEnvironment get current {
    switch (_raw.trim().toLowerCase()) {
      case 'staging':
        return KaamEnvironment.staging;
      case 'prod':
      case '':
        return KaamEnvironment.prod;
      default:
        throw StateError(
          'Invalid KAAM_ENV="$_raw". Allowed values: prod, staging. '
          'No Firebase project was selected.',
        );
    }
  }

  static String get name => current.name;

  static FirebaseOptions get currentPlatformOptions {
    switch (current) {
      case KaamEnvironment.prod:
        return ProdFirebaseOptions.currentPlatform;
      case KaamEnvironment.staging:
        return StagingFirebaseOptions.currentPlatform;
    }
  }
}
