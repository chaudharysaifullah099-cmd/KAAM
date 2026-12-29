import 'package:flutter/foundation.dart';

import '../database/database_service.dart';

/// In-memory stand-in for the backend. Screens read and write through this
/// single object so an action on one screen is visible on every other screen.
final AppState appState = AppState();

class AppState extends ChangeNotifier {
  final Map<String, List<Map<String, String>>> chats = {};
  final List<Map<String, String>> reviews = [];

  final List<Map<String, String>> clientNotifications = [];
  final List<Map<String, String>> workerNotifications = [];
  final Set<String> savedWorkerKeys = {};
  final Set<String> blockedWorkerKeys = {};
  final List<Map<String, String>> savedWorkersCache = [];
  final List<Map<String, String>> blockedWorkersCache = [];

  final Map<String, bool> toggles = {
    'pushNotifications': true,
    'emailUpdates': false,
    'nearbyAlerts': true,
  };

  String language = 'English';
  String verificationStatus = 'Not verified';

  List<Map<String, String>> chat(String key) {
    return chats.putIfAbsent(
      key,
      () => [
        {'from': 'them', 'text': 'Hello! I saw your task. I can start today.'},
        {'from': 'me', 'text': 'Great, please share your plan.'},
        {'from': 'them', 'text': 'Sure. I will send the first draft by tomorrow.'},
      ],
    );
  }

  void addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) {
    final item = <String, String>{
      'type': type,
      'title': title,
      'time': 'Just now',
      ...extra,
    };
    (client ? clientNotifications : workerNotifications).insert(0, item);
    DatabaseService.instance.addNotification(
      client: client,
      type: type,
      title: title,
      extra: extra,
    );
    markChanged();
  }

  void markChanged() => notifyListeners();

  void reset() {
    chats.clear();
    reviews.clear();
    clientNotifications.clear();
    workerNotifications.clear();
    savedWorkerKeys.clear();
    blockedWorkerKeys.clear();
    savedWorkersCache.clear();
    blockedWorkersCache.clear();
    toggles['pushNotifications'] = true;
    toggles['emailUpdates'] = false;
    toggles['nearbyAlerts'] = true;
    language = 'English';
    verificationStatus = 'Not verified';
    markChanged();
  }
}
