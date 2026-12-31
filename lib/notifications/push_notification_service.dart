import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Background isolate may not need manual init on some platforms.
  }
}

/// FCM integration: registers device tokens, listens for foreground pushes,
/// and surfaces them without writing duplicate notification docs to Firestore
/// (backend Cloud Functions are the single source of truth for notification docs).
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  bool _initialized = false;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;

  /// Optional callback invoked when a push arrives while the app is open.
  void Function(String title, String body, Map<String, dynamic> data)?
      onForegroundMessage;

  /// Optional callback invoked when the user taps a push notification.
  void Function(Map<String, dynamic> data)? onNotificationTap;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    if (kIsWeb) return;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title ??
            message.data['title']?.toString() ??
            'New notification';
        final body = message.notification?.body ??
            message.data['body']?.toString() ??
            '';
        final data = Map<String, dynamic>.from(message.data);
        onForegroundMessage?.call(title, body, data);
      });

      // ignore: deprecated_member_use
      await _saveToken(await messaging.getToken());
      // ignore: deprecated_member_use
      _tokenSub = messaging.onTokenRefresh.listen(_saveToken);

      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        _handleOpenedMessage(initial);
      }
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);
    } catch (e) {
      debugPrint('[KAAM FCM] Initialization failed: $e');
    }
  }

  /// Call after sign-in so newly authenticated users immediately persist their token.
  Future<void> syncCurrentToken() async {
    if (kIsWeb) return;
    try {
      // ignore: deprecated_member_use
      await _saveToken(await FirebaseMessaging.instance.getToken());
    } catch (_) {}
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
    final data = Map<String, dynamic>.from(message.data);
    onNotificationTap?.call(data);
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
  }
}
