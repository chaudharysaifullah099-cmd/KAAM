// Production Firebase options (existing kaam-efa04). DO NOT replace with staging values.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class ProdFirebaseOptions {
  static FirebaseOptions get currentPlatform {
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
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError('DefaultFirebaseOptions are not supported for this platform.');
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyC0CpLqFzHcVnFAc3ODc8nvpgvZcaaQq-Q',
    appId: '1:744560311694:web:030ddd8a5f9113c126f8df',
    messagingSenderId: '744560311694',
    projectId: 'kaam-efa04',
    authDomain: 'kaam-efa04.firebaseapp.com',
    storageBucket: 'kaam-efa04.firebasestorage.app',
    measurementId: 'G-1904QCGHQ2',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDQoMYfSkVWVuZ46EuHZL6Ghejkethy62M',
    appId: '1:744560311694:android:a2563c8950e4bfec26f8df',
    messagingSenderId: '744560311694',
    projectId: 'kaam-efa04',
    storageBucket: 'kaam-efa04.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD2Nk3pqn8pCQxft3ya9M6xqOhBq5SK1Tk',
    appId: '1:744560311694:ios:04fcd333115f0d5d26f8df',
    messagingSenderId: '744560311694',
    projectId: 'kaam-efa04',
    storageBucket: 'kaam-efa04.firebasestorage.app',
    iosBundleId: 'com.example.kaam',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyD2Nk3pqn8pCQxft3ya9M6xqOhBq5SK1Tk',
    appId: '1:744560311694:ios:04fcd333115f0d5d26f8df',
    messagingSenderId: '744560311694',
    projectId: 'kaam-efa04',
    storageBucket: 'kaam-efa04.firebasestorage.app',
    iosBundleId: 'com.example.kaam',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyC0CpLqFzHcVnFAc3ODc8nvpgvZcaaQq-Q',
    appId: '1:744560311694:web:1b0b3e9a0791a81a26f8df',
    messagingSenderId: '744560311694',
    projectId: 'kaam-efa04',
    authDomain: 'kaam-efa04.firebaseapp.com',
    storageBucket: 'kaam-efa04.firebasestorage.app',
    measurementId: 'G-JXN67230PL',
  );
}
