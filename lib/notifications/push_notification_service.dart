import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../auth/session.dart';
import '../state/app_state.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Background handler must be a top-level function. Firebase may already be
  // initialized by the host app; guard to avoid duplicate initialization.
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Ignore: background isolate may not need manual init on some platforms.
  }
}

/// Minimal FCM integration. Preserves existing in-app notifications.
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  bool _initialized = false;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    // FCM is primarily for mobile platforms.
    if (kIsWeb) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);

      // Foreground messages: show as in-app notification (existing system).
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title ??
            message.data['title']?.toString() ??
            'New notification';
        final body = message.notification?.body ??
            message.data['body']?.toString() ??
            '';
        final text = body.isEmpty ? title : '$title: $body';
        appState.addNotification(
          client: !UserSession.isWorker,
          type: message.data['type']?.toString() ?? 'message',
          title: text,
          extra: {
            'target': message.data['target']?.toString() ?? '',
          },
        );
      });

      // Save token when available and on refresh.
      // ignore: deprecated_member_use
      await _saveToken(await messaging.getToken());
      // ignore: deprecated_member_use
      _tokenSub = messaging.onTokenRefresh.listen(_saveToken);

      // If app was opened from a notification, record it in-app.
      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        _handleOpenedMessage(initial);
      }
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);
    } catch (e) {
      debugPrint('[KAAM FCM] Initialization failed: $e');
    }
  }

  Future<void> _saveToken(String? token) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || token == null || token.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'fcmTokens': FieldValue.arrayUnion([token]),
        'lastFcmToken': token,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[KAAM FCM] Could not save token: $e');
    }
  }

  void _handleOpenedMessage(RemoteMessage message) {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Notification opened';
    appState.addNotification(
      client: !UserSession.isWorker,
      type: message.data['type']?.toString() ?? 'message',
      title: title,
      extra: {'target': message.data['target']?.toString() ?? ''},
    );
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _foregroundSub?.cancel();
  }
}
