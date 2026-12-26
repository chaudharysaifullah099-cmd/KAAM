import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../auth/session.dart';
import '../client_screens/sample_data.dart';
import '../state/app_state.dart';
import '../worker_screens/worker_sample_data.dart';
import 'database_service.dart';

/// Friendly messages surfaced to users for Firestore problems.
class FirestoreMessages {
  FirestoreMessages._();

  static const permissionDenied =
      'You don\'t have permission to do that. Please sign in and try again.';
  static const network =
      'Network error. Please check your connection and try again.';
  static const unavailable = 'Service is temporarily unavailable. Please try again.';
  static const notFound = 'We couldn\'t find that data.';
  static const missingUserDocument =
      'Your profile could not be found. We\'re setting it up.';
  static const unknown = 'Couldn\'t complete that action. Please try again.';
}

/// Converts a [FirebaseException] from Cloud Firestore into a friendly message.
String firestoreMessage(Object error) {
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return FirestoreMessages.permissionDenied;
      case 'unavailable':
      case 'deadline-exceeded':
      case 'cancelled':
        return FirestoreMessages.network;
      case 'unauthenticated':
        return FirestoreMessages.permissionDenied;
      case 'not-found':
        return FirestoreMessages.notFound;
      case 'failed-precondition':
        return FirestoreMessages.unknown;
      case 'network-request-failed':
        return FirestoreMessages.network;
      default:
        return FirestoreMessages.unknown;
    }
  }
  final text = error.toString().toLowerCase();
  if (text.contains('network') ||
      text.contains('socket') ||
      text.contains('timeout') ||
      text.contains('unavailable')) {
    return FirestoreMessages.network;
  }
  return FirestoreMessages.unknown;
}

void firestoreDebugLog(String message) {
  if (kDebugMode) {
    debugPrint('[KAAM Firestore] $message');
  }
}

class FirestoreDatabaseService implements DatabaseService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  bool _ready = false;
  StreamSubscription<User?>? _authSub;

  /// The signed-in Firebase UID. NEVER falls back to 'sample' or any other
  /// user. When null, no Firestore reads/writes are performed.
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Called (in debug AND release) with a friendly message when a Firestore
  /// operation fails. Wired up by the app to show a toast. Optional.
  void Function(String message)? onFirestoreError;

  String? _lastReportedError;

  @override
  Future<void> initialize() async {
    _ready = true;

    // React to authentication. Firestore is ONLY touched once we know a user
    // is authenticated, so no operation runs before auth completes.
    _authSub?.cancel();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        // Signed out: do not run any Firestore operation (would be
        // permission-denied against `request.auth == null`).
        _lastReportedError = null;
        return;
      }
      _loadForUser(user);
    });

    // If a user is already authenticated (e.g. restored session), load now.
    final current = FirebaseAuth.instance.currentUser;
    if (current != null) {
      _loadForUser(current);
    }
  }

  /// Each step runs in its own [_run]; one failing step cannot block the rest.
  Future<void> _loadForUser(User user) async {
    await _run(() => _ensureUserDocument(user));
    await _run(() => _ensureUserCollections(user));
    await loadSharedData();
    await syncCurrentUser();
  }

  /// Ensures user-owned container docs exist so required user-specific
  /// Firestore paths are initialized for authenticated users (idempotent).
  /// No fake domain records are created.
  Future<void> _ensureUserCollections(User user) async {
    final uid = user.uid;
    // Notifications container doc (subcollection items created on real events).
    final notifRef = _db.collection('notifications').doc(uid);
    final notifSnap = await notifRef.get();
    if (!notifSnap.exists) {
      await notifRef.set({
        'ownerId': uid,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'type': 'container',
      }, SetOptions(merge: true));
    }
  }

  Future<void> dispose() async {
    await _authSub?.cancel();
    _authSub = null;
  }

  /// Runs a Firestore action. Never throws to callers; logs technical detail in
  /// debug mode and reports a friendly message via [onFirestoreError].
  Future<void> _run(Future<void> Function() action) async {
    if (!_ready) return;
    // No Firestore operations when there is no authenticated user.
    if (_uid == null) return;
    try {
      await action();
      _lastReportedError = null;
    } on FirebaseException catch (e, stack) {
      _report(e, stack);
    } catch (e, stack) {
      _report(e, stack);
    }
  }

  void _report(Object error, StackTrace stack) {
    final message = firestoreMessage(error);
    firestoreDebugLog(
      '${error.runtimeType}: $error\n$stack',
    );
    // Avoid spamming identical consecutive messages.
    if (message != _lastReportedError) {
      _lastReportedError = message;
      onFirestoreError?.call(message);
    }
  }

  Map<String, String> stringMap(Object? value) {
    if (value is! Map) return const <String, String>{};
    return value.map((key, v) => MapEntry(key.toString(), v.toString()));
  }

  int createdAt(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final value = doc.data()['createdAt'];
    if (value is int) return value;
    if (value is Timestamp) return value.microsecondsSinceEpoch;
    return 0;
  }

  /// Creates the private `users/{uid}` profile document if it does not exist.
  /// Document id == Firebase UID and `set(merge: true)` guarantee a single
  /// document; concurrent calls cannot create duplicates. Existing fields are
  /// never overwritten.
  Future<void> _ensureUserDocument(User user) async {
    final uid = user.uid;
    final ref = _db.collection('users').doc(uid);
    final snap = await ref.get();
    if (snap.exists) return;
    await ref.set({
      'email': user.email ?? '',
      'name': user.displayName ?? '',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
      'verificationStatus': appState.verificationStatus,
      'language': appState.language,
      'toggles': Map<String, bool>.from(appState.toggles),
    }, SetOptions(merge: true));
  }

  Future<void> loadSharedData() async {
    // Each collection loads independently so one failing read cannot blank the
    // others.
    await _run(_loadTasks);
    await _run(_loadJobs);
    await _run(_loadWorkers);
    await _run(_loadReviews);
    await _run(_loadChats);
  }

  Future<void> _loadTasks() async {
    final snapshot = await _db.collection('tasks').get();
    final docs = snapshot.docs.toList()
      ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));

    final client = <Map<String, String>>[];
    final open = <Map<String, String>>[];
    final uid = _uid;

    for (final doc in docs) {
      final data = doc.data();
      final item = stringMap(data['data']);
      if (item.isEmpty) continue;
      final owner = data['ownerId'] as String?;
      // Keep ownerId in the map for UI checks (self-offer prevention, ownership).
      if (owner != null && owner.isNotEmpty) {
        item['ownerId'] = owner;
      }
      item['docId'] = doc.id;
      final visible = owner == uid;
      if (data['kind'] == 'open') {
        open.add(item);
      } else if (visible) {
        client.add(item);
      }
    }

    // For authenticated users, show only their own client tasks (or empty).
    if (uid != null) {
      myTasks
        ..clear()
        ..addAll(client);
    } else if (client.isNotEmpty) {
      myTasks
        ..clear()
        ..addAll(client);
    }
    if (open.isNotEmpty) {
      openTasks
        ..clear()
        ..addAll(open);
    }
    appState.markChanged();
  }

  Future<void> _loadJobs() async {
    final snapshot = await _db.collection('jobs').get();
    final docs = snapshot.docs.toList()
      ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
    final jobs = <Map<String, String>>[];
    final applied = <String>{};
    final uid = _uid;

    for (final doc in docs) {
      final data = doc.data();
      final owner = data['ownerId'] as String?;
      if (owner != null && owner != 'sample' && owner != uid) continue;
      final item = stringMap(data['data']);
      if (item.isEmpty) continue;
      jobs.add(item);
      final title = item['title'];
      if (title != null) applied.add(title);
    }

    if (jobs.isNotEmpty) {
      myJobs
        ..clear()
        ..addAll(jobs);
    }
    appliedTasks
      ..clear()
      ..addAll(applied);
    appState.markChanged();
  }

  Future<void> _loadWorkers() async {
    final snapshot = await _db.collection('workers').get();
    final workers = <Map<String, String>>[];
    for (final doc in snapshot.docs) {
      final item = stringMap(doc.data()['data']);
      if (item.isNotEmpty) workers.add(item);
    }
    if (workers.isNotEmpty) {
      workerList
        ..clear()
        ..addAll(workers);
    }
    appState.markChanged();
  }

  Future<void> _loadReviews() async {
    final snapshot = await _db.collection('reviews').get();
    final reviews = <Map<String, String>>[];
    for (final doc in snapshot.docs) {
      final item = stringMap(doc.data()['data']);
      if (item.isNotEmpty) reviews.add(item);
    }
    if (reviews.isNotEmpty) {
      appState.reviews
        ..clear()
        ..addAll(reviews);
    }
    appState.markChanged();
  }

  Future<void> _loadChats() async {
    final chatSnapshot = await _db.collection('chats').get();
    for (final doc in chatSnapshot.docs) {
      try {
        final messages = await _db
            .collection('chats')
            .doc(doc.id)
            .collection('messages')
            .get();
        if (messages.docs.isEmpty) continue;
        final key = Uri.decodeComponent(doc.id);
        final items = <Map<String, String>>[];
        final sorted = messages.docs.toList()
          ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
        for (final message in sorted.reversed) {
          items.add(stringMap(message.data()['data']));
        }
        appState.chats[key] = items;
      } catch (e) {
        // One unreadable chat must not break the rest.
        firestoreDebugLog('Could not read chat ${doc.id}: $e');
      }
    }
    appState.markChanged();
  }

  @override
  Future<void> syncCurrentUser() => _run(() async {
        final uid = _uid;
        if (uid == null) return;

        final ref = _db.collection('users').doc(uid);
        final snapshot = await ref.get();
        // Missing user document: not an error. Handled gracefully; profile is
        // created by saveProfile()/_ensureUserDocument.
        if (!snapshot.exists) {
          firestoreDebugLog('users/$uid document missing; not an error.');
        }
        final user = snapshot.data();
        if (user != null) {
          final name = user['name'] as String?;
          final email = user['email'] as String?;
          final role = user['role'] as String?;
          if (name != null && name.isNotEmpty) {
            UserSession.name = name;
          }
          if (email != null && email.isNotEmpty) {
            UserSession.email = email;
          }
          // Never trust a Firestore-stored admin role; admin is granted only by
          // Firebase Auth custom claim (checked after sync).
          if (role != null && role.isNotEmpty && role != 'admin') {
            UserSession.role = role;
          }
          final skills = user['skills'];
          UserSession.saveProfile(
            city: user['city'] as String?,
            bio: user['bio'] as String?,
            workPreference: user['workPreference'] as String?,
            skills: skills is List
                ? skills.map((s) => s.toString()).toSet()
                : null,
          );
          final status = user['verificationStatus'] as String?;
          if (status != null && status.isNotEmpty) {
            appState.verificationStatus = status;
          }
          final accountStatus = user['accountStatus'] as String?;
          if (accountStatus != null && accountStatus.isNotEmpty) {
            UserSession.accountStatus = accountStatus;
          }
          final language = user['language'] as String?;
          if (language != null && language.isNotEmpty) {
            appState.language = language;
          }
          final toggles = user['toggles'];
          if (toggles is Map) {
            for (final entry in toggles.entries) {
              final key = entry.key.toString();
              if (appState.toggles.containsKey(key) && entry.value is bool) {
                appState.toggles[key] = entry.value as bool;
              }
            }
          }
          appState.markChanged();
        }

        final notificationSnapshot = await _db
            .collection('notifications')
            .doc(uid)
            .collection('items')
            .get();
        if (notificationSnapshot.docs.isEmpty) return;
        final docs = notificationSnapshot.docs.toList()
          ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
        final clientItems = <Map<String, String>>[];
        final workerItems = <Map<String, String>>[];
        for (final doc in docs) {
          final item = stringMap(doc.data()['data']);
          if (item.isEmpty) continue;
          if (doc.data()['audience'] == 'client') {
            clientItems.add(item);
          } else {
            workerItems.add(item);
          }
        }
        appState.clientNotifications
          ..clear()
          ..addAll(clientItems);
        appState.workerNotifications
          ..clear()
          ..addAll(workerItems);
        appState.markChanged();
      });

  @override
  Future<void> saveProfile() => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final user = <String, Object?>{
          'email': UserSession.email,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        };
        if (UserSession.name.isNotEmpty) user['name'] = UserSession.name;
        // Never persist admin role from the client; admin is provisioned via
        // trusted Admin SDK custom claim.
        if (UserSession.role.isNotEmpty && UserSession.role != 'admin') {
          user['role'] = UserSession.role;
        }
        if (UserSession.city.isNotEmpty) user['city'] = UserSession.city;
        if (UserSession.bio.isNotEmpty) user['bio'] = UserSession.bio;
        if (UserSession.skills.isNotEmpty) {
          user['skills'] = UserSession.skills.toList();
        }
        user['workPreference'] = UserSession.workPreference;
        final ref = _db.collection('users').doc(uid);
        final existing = await ref.get();
        final hasVerification = existing.data()?.containsKey('verificationStatus') ?? false;
        if (!existing.exists || !hasVerification) {
          user['verificationStatus'] = appState.verificationStatus;
          user['language'] = appState.language;
          user['toggles'] = Map<String, bool>.from(appState.toggles);
        }
        await ref.set(user, SetOptions(merge: true));

        if (UserSession.isWorker && UserSession.name.isNotEmpty) {
          final initials = UserSession.initials;
          await _db.collection('workers').doc(uid).set({
            'data': {
              'initials': initials,
              'name': UserSession.name,
              'role': UserSession.skills.isNotEmpty
                  ? UserSession.skills.first
                  : 'Worker',
              'category': UserSession.skills.isNotEmpty
                  ? UserSession.skills.first
                  : 'Other',
              'score': '90',
              'tasks': '0',
              'city': UserSession.city,
              'bio': UserSession.bio,
              'skills': UserSession.skills.join(', '),
            },
            'updatedAt': DateTime.now().millisecondsSinceEpoch,
          }, SetOptions(merge: true));
          await _loadWorkers();
        }
      });

  @override
  Future<void> saveSettings() => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        await _db.collection('users').doc(uid).set({
          'language': appState.language,
          'toggles': Map<String, bool>.from(appState.toggles),
        }, SetOptions(merge: true));
      });

  @override
  Future<void> saveVerificationStatus(String status) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        await _db.collection('users').doc(uid).set({
          'verificationStatus': status,
        }, SetOptions(merge: true));
      });

  @override
  Future<void> addTask(Map<String, String> task) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final taskId = (task['taskId'] ?? task['docId'] ?? '').isNotEmpty
            ? (task['taskId'] ?? task['docId']!)
            : _db.collection('tasks').doc().id;
        final now = DateTime.now().millisecondsSinceEpoch;
        final clientRef = _db.collection('tasks').doc(taskId);
        final openRef = _db.collection('tasks').doc('${taskId}_open');
        final batch = _db.batch();
        batch.set(clientRef, {
          'kind': 'client',
          'taskId': taskId,
          'ownerId': uid,
          'data': {
            ...task,
            'taskId': taskId,
            'docId': taskId,
          },
          'title': task['title'] ?? '',
          'status': task['status'] ?? 'Open',
          'createdAt': now,
          'updatedAt': now,
        }, SetOptions(merge: true));
        batch.set(openRef, {
          'kind': 'open',
          'taskId': taskId,
          'ownerId': uid,
          'data': {
            'taskId': taskId,
            'title': task['title'] ?? '',
            'category': task['category'] ?? 'Other',
            'due': task['deadline'] != null
                ? 'Due ${task['deadline']}'
                : 'Due soon',
            'price': (task['budget'] ?? '0').replaceAll(RegExp(r'[^0-9]'), ''),
            'where': task['location'] ?? 'Remote',
            'mode': task['workType'] ?? 'Remote',
            'km': '',
            'client': UserSession.name.isEmpty ? 'Client' : UserSession.name,
            'ownerId': uid,
            'posted': 'Just now',
            'description': task['description'] ?? '',
          },
          'title': task['title'] ?? '',
          'status': 'Open',
          'createdAt': now,
          'updatedAt': now,
        }, SetOptions(merge: true));
        await batch.commit();
      });

  @override
  Future<void> updateTask(String title, Map<String, String> changes) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final snapshot =
            await _db.collection('tasks').where('title', isEqualTo: title).get();
        final batch = _db.batch();
        for (final doc in snapshot.docs) {
          if (doc.data()['ownerId'] != uid) continue;
          final kind = doc.data()['kind'];
          final update = <String, Object?>{};
          if (kind == 'client') {
            for (final entry in changes.entries) {
              update['data.${entry.key}'] = entry.value;
            }
            if (changes.containsKey('status')) {
              update['status'] = changes['status'];
            }
            if (changes.containsKey('title')) {
              update['title'] = changes['title'];
            }
          } else if (kind == 'open') {
            // Map client-field changes to the open-task data shape.
            if (changes.containsKey('title')) {
              update['data.title'] = changes['title'];
              update['title'] = changes['title'];
            }
            if (changes.containsKey('category')) {
              update['data.category'] = changes['category'];
            }
            if (changes.containsKey('description')) {
              update['data.description'] = changes['description'];
            }
            if (changes.containsKey('budget')) {
              update['data.price'] = (changes['budget'] ?? '').replaceAll(RegExp(r'[^0-9]'), '');
            }
            if (changes.containsKey('location')) {
              update['data.where'] = changes['location'];
            }
            if (changes.containsKey('workType')) {
              update['data.mode'] = changes['workType'];
            }
            if (changes.containsKey('deadline')) {
              final d = changes['deadline'] ?? '';
              update['data.due'] = d.isEmpty ? 'Due soon' : 'Due $d';
            }
            if (changes.containsKey('status')) {
              update['status'] = changes['status'];
            }
          } else {
            continue;
          }
          if (update.isNotEmpty) batch.update(doc.reference, update);
        }
        await batch.commit();
      });

  @override
  Future<void> updateTaskById(String taskId, Map<String, String> changes) => _run(() async {
        final uid = _uid;
        if (uid == null || taskId.isEmpty) return;
        final byField = await _db.collection('tasks').where('taskId', isEqualTo: taskId).get();
        final docs = <DocumentSnapshot<Map<String, dynamic>>>[...byField.docs];
        if (docs.isEmpty) {
          final clientDoc = await _db.collection('tasks').doc(taskId).get();
          if (clientDoc.exists) docs.add(clientDoc);
          final openDoc = await _db.collection('tasks').doc('${taskId}_open').get();
          if (openDoc.exists) docs.add(openDoc);
        }
        if (docs.isEmpty) {
          // Legacy fallback: no stable ID match.
          return;
        }
        final batch = _db.batch();
        for (final doc in docs) {
          final data = doc.data();
          if (data == null) continue;
          if (data['ownerId'] != uid) continue;
          final kind = data['kind'];
          final update = <String, Object?>{'updatedAt': DateTime.now().millisecondsSinceEpoch};
          if (kind == 'client') {
            for (final entry in changes.entries) {
              update['data.${entry.key}'] = entry.value;
            }
            if (changes.containsKey('status')) update['status'] = changes['status'];
            if (changes.containsKey('title')) update['title'] = changes['title'];
          } else if (kind == 'open') {
            if (changes.containsKey('title')) {
              update['data.title'] = changes['title'];
              update['title'] = changes['title'];
            }
            if (changes.containsKey('category')) update['data.category'] = changes['category'];
            if (changes.containsKey('description')) update['data.description'] = changes['description'];
            if (changes.containsKey('budget')) {
              update['data.price'] = (changes['budget'] ?? '').replaceAll(RegExp(r'[^0-9]'), '');
            }
            if (changes.containsKey('location')) update['data.where'] = changes['location'];
            if (changes.containsKey('workType')) update['data.mode'] = changes['workType'];
            if (changes.containsKey('deadline')) {
              final d = changes['deadline'] ?? '';
              update['data.due'] = d.isEmpty ? 'Due soon' : 'Due $d';
            }
            if (changes.containsKey('status')) update['status'] = changes['status'];
          } else {
            continue;
          }
          batch.update(doc.reference, update);
        }
        await batch.commit();
      });

  @override
  Future<void> deleteTaskById(String taskId) => _run(() async {
        final uid = _uid;
        if (uid == null || taskId.isEmpty) return;
        final byField = await _db.collection('tasks').where('taskId', isEqualTo: taskId).get();
        final docs = <DocumentSnapshot<Map<String, dynamic>>>[...byField.docs];
        if (docs.isEmpty) {
          final clientDoc = await _db.collection('tasks').doc(taskId).get();
          if (clientDoc.exists) docs.add(clientDoc);
          final openDoc = await _db.collection('tasks').doc('${taskId}_open').get();
          if (openDoc.exists) docs.add(openDoc);
        }
        final batch = _db.batch();
        var deletedTitle = '';
        for (final doc in docs) {
          final data = doc.data();
          if (data == null) continue;
          if (data['ownerId'] != uid) continue;
          deletedTitle = (data['title'] ?? deletedTitle).toString();
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (deletedTitle.isNotEmpty) {
          await deleteOffersForTask(deletedTitle);
          try {
            await _db.collection('savedJobs').doc(_savedJobDocId(deletedTitle)).delete();
          } catch (_) {}
        }
      });

  Future<DocumentReference<Map<String, dynamic>>?> _jobFor(
    String title,
  ) async {
    final uid = _uid;
    final snapshot = await _db
        .collection('jobs')
        .where('title', isEqualTo: title)
        .get();
    // Only consider jobs owned by this user.
    for (final doc in snapshot.docs) {
      if (doc.data()['ownerId'] == uid) return doc.reference;
    }
    return null;
  }

  @override
  Future<void> addJob(Map<String, String> job) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        await _db.collection('jobs').add({
          'ownerId': uid,
          'data': job,
          'title': job['title'] ?? '',
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  Future<void> updateJob(String title, Map<String, String> changes) => _run(() async {
        final reference = await _jobFor(title);
        if (reference == null) return;
        final update = <String, Object?>{};
        for (final entry in changes.entries) {
          update['data.${entry.key}'] = entry.value;
        }
        await reference.update(update);
      });

  @override
  Future<void> deleteJob(String title) => _run(() async {
        final reference = await _jobFor(title);
        if (reference == null) return;
        await reference.delete();
      });

  @override
  Future<void> addEarning(Map<String, String> earning) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        await _db.collection('earnings').add({
          'ownerId': uid,
          'data': earning,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  Future<Map<String, dynamic>> addReview(Map<String, String> review) async {
    final uid = _uid;
    if (uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    final reviewedUserId = (review['reviewedUserId'] ?? '').trim();
    final jobId = (review['jobId'] ?? '').trim();
    final taskId = (review['taskId'] ?? '').trim();
    final rating = int.tryParse((review['rating'] ?? '').trim()) ?? 0;
    if (reviewedUserId.isEmpty) {
      return {'ok': false, 'message': 'Reviewed worker is missing.'};
    }
    if (reviewedUserId == uid) {
      return {'ok': false, 'message': 'You cannot review yourself.'};
    }
    if (jobId.isEmpty) {
      return {'ok': false, 'message': 'Job reference is required for a review.'};
    }
    if (rating < 1 || rating > 5) {
      return {'ok': false, 'message': 'Rating must be between 1 and 5.'};
    }

    try {
      // Verify job exists and belongs to this client/reviewed worker, and is completed.
      final jobSnap = await _db.collection('jobs').doc(jobId).get();
      if (!jobSnap.exists) {
        return {'ok': false, 'message': 'Completed job not found. Review cannot be submitted.'};
      }
      final job = jobSnap.data() ?? <String, dynamic>{};
      final jobClientId = (job['clientId'] ?? job['ownerId'] ?? '').toString();
      final jobWorkerId = (job['workerId'] ?? '').toString();
      final jobStatus = (job['status'] ?? (job['data'] is Map ? (job['data'] as Map)['status'] : '') ?? '').toString();
      if (jobClientId.isNotEmpty && jobClientId != uid) {
        return {'ok': false, 'message': 'You are not allowed to review this job.'};
      }
      if (jobWorkerId.isNotEmpty && jobWorkerId != reviewedUserId) {
        return {'ok': false, 'message': 'Review target does not match the job worker.'};
      }
      if (jobStatus.isNotEmpty && jobStatus != 'Completed') {
        return {'ok': false, 'message': 'Reviews are allowed only after job completion.'};
      }

      // Prevent duplicate review per job.
      final existing = await _db.collection('reviews').where('jobId', isEqualTo: jobId).get();
      final duplicate = existing.docs.any((d) {
        final data = d.data();
        return (data['authorId'] ?? '').toString() == uid;
      });
      if (duplicate) {
        return {'ok': false, 'message': 'You have already submitted a review for this job.'};
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      await _db.collection('reviews').add({
        'data': {
          ...review,
          'rating': '$rating',
        },
        'authorId': uid,
        'reviewerId': uid,
        'reviewedUserId': reviewedUserId,
        'jobId': jobId,
        'taskId': taskId,
        'taskTitle': (review['taskTitle'] ?? review['task'] ?? '').toString(),
        'rating': rating,
        'createdAt': now,
        'updatedAt': now,
      });
      return {'ok': true, 'message': 'Review submitted.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<void> addChatMessage(String key, Map<String, String> message, {List<String> participantIds = const []}) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final chat = _db.collection('chats').doc(Uri.encodeComponent(key));
        final participants = <String>{
          uid,
          ...participantIds.where((e) => e.isNotEmpty),
        }.toList();
        final chatData = <String, Object?>{
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
          'lastMessage': message['text'] ?? '',
          'lastSenderId': uid,
        };
        // Only set participants when known; do not fabricate unknown IDs.
        if (participants.length > 1) {
          chatData['participants'] = participants;
        }
        await chat.set(chatData, SetOptions(merge: true));
        await chat.collection('messages').add({
          'data': message,
          'senderId': uid,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  Future<void> addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) =>
      _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final data = <String, String>{
          'type': type,
          'title': title,
          'time': 'Just now',
          ...extra,
        };
        await _db
            .collection('notifications')
            .doc(uid)
            .collection('items')
            .add({
          'data': data,
          'audience': client ? 'client' : 'worker',
          'senderId': uid,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  Future<void> addNotificationForUser({
    required String targetUserId,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) =>
      _run(() async {
        final uid = _uid;
        if (uid == null || targetUserId.isEmpty) return;
        final data = <String, String>{
          'type': type,
          'title': title,
          'time': 'Just now',
          ...extra,
        };
        await _db
            .collection('notifications')
            .doc(targetUserId)
            .collection('items')
            .add({
          'data': data,
          'audience': 'user',
          'senderId': uid,
          'recipientId': targetUserId,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  Future<void> deleteTask(String title) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final snapshot =
            await _db.collection('tasks').where('title', isEqualTo: title).get();
        final batch = _db.batch();
        for (final doc in snapshot.docs) {
          if (doc.data()['ownerId'] != uid) continue;
          batch.delete(doc.reference);
        }
        await batch.commit();
        // Clean up related offers owned by this task owner.
        await deleteOffersForTask(title);
        // Remove owner's own saved copy if present (ignore errors).
        try {
          await _db.collection('savedJobs').doc(_savedJobDocId(title)).delete();
        } catch (_) {}
      });

  @override
  Future<void> addOffer(Map<String, String> offer) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final taskTitle = offer['taskTitle'] ?? '';
        final taskOwnerId = offer['taskOwnerId'] ?? '';
        if (taskTitle.isEmpty) return;
        // Prevent self-offer.
        if (taskOwnerId.isNotEmpty && taskOwnerId == uid) return;
        // Prevent duplicate offer by same worker for same task.
        // Query by workerId so rules allow the read.
        final existing = await _db
            .collection('offers')
            .where('workerId', isEqualTo: uid)
            .get();
        final already = existing.docs.any((d) =>
            (d.data()['taskTitle'] ?? '').toString() == taskTitle);
        if (already) return;
        await _db.collection('offers').add({
          'taskTitle': taskTitle,
          'taskOwnerId': taskOwnerId,
          'workerId': uid,
          'workerName': offer['workerName'] ?? '',
          'price': offer['price'] ?? '',
          'message': offer['message'] ?? '',
          'status': 'Pending',
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  Future<List<Map<String, String>>> getOffersForTask(String taskTitle) async {
    final uid = _uid;
    if (uid == null) return [];
    try {
      // Filter by taskOwnerId so Firestore rules allow the query.
      final snapshot = await _db
          .collection('offers')
          .where('taskOwnerId', isEqualTo: uid)
          .get();
      final items = <Map<String, String>>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if ((data['taskTitle'] ?? '').toString() != taskTitle) continue;
        items.add({
          'id': doc.id,
          'taskTitle': (data['taskTitle'] ?? '').toString(),
          'taskOwnerId': (data['taskOwnerId'] ?? '').toString(),
          'workerId': (data['workerId'] ?? '').toString(),
          'workerName': (data['workerName'] ?? '').toString(),
          'price': (data['price'] ?? '').toString(),
          'message': (data['message'] ?? '').toString(),
          'status': (data['status'] ?? 'Pending').toString(),
        });
      }
      items.sort((a, b) => (b['id'] ?? '').compareTo(a['id'] ?? ''));
      return items;
    } catch (e, stack) {
      _report(e, stack);
      return [];
    }
  }

  @override
  Future<Map<String, dynamic>> acceptOfferTransaction(String offerId) async {
    final uid = _uid;
    if (uid == null) {
      return {'ok': false, 'message': 'You must be signed in.'};
    }
    if (offerId.isEmpty) {
      return {'ok': false, 'message': 'Offer not found.'};
    }

    try {
      final offerRef = _db.collection('offers').doc(offerId);
      final offerSnap = await offerRef.get();
      if (!offerSnap.exists) {
        return {'ok': false, 'message': 'Offer not found.'};
      }
      final offer = offerSnap.data() ?? <String, dynamic>{};
      final taskOwnerId = (offer['taskOwnerId'] ?? '').toString();
      final workerId = (offer['workerId'] ?? '').toString();
      final taskId = (offer['taskId'] ?? '').toString();
      final taskTitle = (offer['taskTitle'] ?? '').toString();
      final workerName = (offer['workerName'] ?? 'Worker').toString();
      final price = (offer['price'] ?? '0').toString();
      final status = (offer['status'] ?? 'Pending').toString();

      if (taskOwnerId != uid) {
        return {'ok': false, 'message': 'You do not have permission to accept this offer.'};
      }
      if (status != 'Pending') {
        return {'ok': false, 'message': 'This offer is no longer pending.'};
      }
      if (workerId.isEmpty || taskTitle.isEmpty) {
        return {'ok': false, 'message': 'Offer data is incomplete.'};
      }

      // Resolve task docs (prefer stable taskId; fallback to legacy title-owned docs).
      final taskDocs = <DocumentSnapshot<Map<String, dynamic>>>[];
      if (taskId.isNotEmpty) {
        final byField = await _db.collection('tasks').where('taskId', isEqualTo: taskId).get();
        taskDocs.addAll(byField.docs);
        if (taskDocs.isEmpty) {
          final main = await _db.collection('tasks').doc(taskId).get();
          if (main.exists) taskDocs.add(main);
          final open = await _db.collection('tasks').doc('${taskId}_open').get();
          if (open.exists) taskDocs.add(open);
        }
      } else {
        final legacy = await _db.collection('tasks').where('title', isEqualTo: taskTitle).get();
        for (final d in legacy.docs) {
          if ((d.data()['ownerId'] ?? '').toString() == uid) taskDocs.add(d);
        }
      }
      if (taskDocs.isEmpty) {
        return {'ok': false, 'message': 'Task not found.'};
      }

      // Find the client task doc to validate status.
      DocumentSnapshot<Map<String, dynamic>>? clientTaskDoc;
      for (final d in taskDocs) {
        final data = d.data();
        if (data == null) continue;
        if (data['kind'] == 'client') {
          clientTaskDoc = d;
          break;
        }
      }
      clientTaskDoc ??= taskDocs.first;
      final clientTaskData = clientTaskDoc.data() ?? <String, dynamic>{};
      if ((clientTaskData['ownerId'] ?? '').toString() != uid) {
        return {'ok': false, 'message': 'You do not have permission to accept offers for this task.'};
      }
      final taskStatus = (clientTaskData['status'] ?? 'Open').toString();
      if (taskStatus != 'Open') {
        return {'ok': false, 'message': 'This task is not open for acceptance.'};
      }

      // Pre-read competing offers (queries cannot run inside transaction).
      final offersByOwner = await _db.collection('offers').where('taskOwnerId', isEqualTo: uid).get();
      final competing = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      for (final d in offersByOwner.docs) {
        final data = d.data();
        final sameTask = taskId.isNotEmpty
            ? ((data['taskId'] ?? '').toString() == taskId)
            : ((data['taskTitle'] ?? '').toString() == taskTitle);
        if (sameTask) competing.add(d);
      }

      final resolvedTaskId = taskId.isNotEmpty
          ? taskId
          : ((clientTaskData['taskId'] ?? clientTaskDoc.id).toString());
      final jobId = 'job_$resolvedTaskId';
      final jobRef = _db.collection('jobs').doc(jobId);
      final notificationId = 'offer_accept_${offerId}_$workerId';
      final notificationRef = _db
          .collection('notifications')
          .doc(workerId)
          .collection('items')
          .doc(notificationId);

      await _db.runTransaction((tx) async {
        final freshOfferSnap = await tx.get(offerRef);
        if (!freshOfferSnap.exists) {
          throw Exception('Offer not found.');
        }
        final freshOffer = freshOfferSnap.data() ?? <String, dynamic>{};
        if ((freshOffer['taskOwnerId'] ?? '').toString() != uid) {
          throw Exception('You do not have permission to accept this offer.');
        }
        if ((freshOffer['status'] ?? 'Pending').toString() != 'Pending') {
          throw Exception('This offer is no longer pending.');
        }

        final freshTaskSnaps = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final d in taskDocs) {
          freshTaskSnaps.add(await tx.get(d.reference));
        }
        DocumentSnapshot<Map<String, dynamic>>? freshClientTask;
        for (final d in freshTaskSnaps) {
          final data = d.data();
          if (data == null) continue;
          if ((data['kind'] ?? '') == 'client') {
            freshClientTask = d;
            break;
          }
        }
        freshClientTask ??= freshTaskSnaps.isNotEmpty ? freshTaskSnaps.first : null;
        if (freshClientTask == null || !freshClientTask.exists) {
          throw Exception('Task not found.');
        }
        final freshTaskData = freshClientTask.data() ?? <String, dynamic>{};
        if ((freshTaskData['ownerId'] ?? '').toString() != uid) {
          throw Exception('You do not have permission to accept offers for this task.');
        }
        final freshTaskStatus = (freshTaskData['status'] ?? 'Open').toString();
        if (freshTaskStatus != 'Open') {
          throw Exception('This task is not open for acceptance.');
        }

        final existingJob = await tx.get(jobRef);
        if (existingJob.exists) {
          throw Exception('A job has already been created for this task.');
        }

        final now = DateTime.now().millisecondsSinceEpoch;

        // Accept selected offer.
        tx.update(offerRef, {
          'status': 'Accepted',
          'acceptedAt': now,
          'updatedAt': now,
        });

        // Reject competing pending offers.
        for (final d in competing) {
          if (d.id == offerId) continue;
          final fresh = await tx.get(d.reference);
          if (!fresh.exists) continue;
          final freshData = fresh.data() ?? <String, dynamic>{};
          if ((freshData['status'] ?? 'Pending').toString() == 'Pending') {
            tx.update(d.reference, {
              'status': 'Rejected',
              'rejectedAt': now,
              'updatedAt': now,
            });
          }
        }

        // Update task docs (client + open).
        for (final d in freshTaskSnaps) {
          if (!d.exists) continue;
          final data = d.data() ?? <String, dynamic>{};
          final kind = (data['kind'] ?? '').toString();
          if (kind == 'client') {
            tx.update(d.reference, {
              'status': 'In Progress',
              'title': taskTitle,
              'taskId': resolvedTaskId,
              'acceptedOfferId': offerId,
              'acceptedWorkerId': workerId,
              'acceptedWorkerName': workerName,
              'data.status': 'In Progress',
              'data.info': 'Rs. $price - Hired: $workerName',
              'data.action': 'Open Chat',
              'data.worker': workerName,
              'data.workerId': workerId,
              'data.taskId': resolvedTaskId,
              'updatedAt': now,
            });
          } else if (kind == 'open') {
            tx.update(d.reference, {
              'status': 'In Progress',
              'taskId': resolvedTaskId,
              'title': taskTitle,
              'data.status': 'In Progress',
              'data.taskId': resolvedTaskId,
              'updatedAt': now,
            });
          }
        }

        // Create exactly one job (deterministic ID prevents duplicates).
        tx.set(jobRef, {
          'jobId': jobId,
          'taskId': resolvedTaskId,
          'offerId': offerId,
          'ownerId': uid, // client owner
          'clientId': uid,
          'workerId': workerId,
          'workerName': workerName,
          'taskTitle': taskTitle,
          'title': taskTitle,
          'status': 'In Progress',
          'amount': 'Rs. $price',
          'price': price,
          'createdAt': now,
          'updatedAt': now,
          'data': {
            'title': taskTitle,
            'client': (freshTaskData['data'] is Map ? ((freshTaskData['data'] as Map)['client'] ?? '') : '').toString().isNotEmpty
                ? ((freshTaskData['data'] as Map)['client']).toString()
                : (UserSession.name.isEmpty ? 'Client' : UserSession.name),
            'worker': workerName,
            'status': 'In Progress',
            'amount': 'Rs. $price',
            'taskId': resolvedTaskId,
            'offerId': offerId,
            'clientId': uid,
            'workerId': workerId,
            'jobId': jobId,
          },
        });

        // Notification (deterministic ID prevents duplicates on retry).
        tx.set(notificationRef, {
          'data': {
            'type': 'accepted',
            'title': 'Your offer for "$taskTitle" was accepted',
            'time': 'Just now',
            'taskTitle': taskTitle,
            'taskId': resolvedTaskId,
            'offerId': offerId,
            'jobId': jobId,
            'status': 'Accepted',
          },
          'audience': 'worker',
          'senderId': uid,
          'recipientId': workerId,
          'createdAt': now,
          'updatedAt': now,
        }, SetOptions(merge: true));
      });

      return {
        'ok': true,
        'message': 'Offer accepted.',
        'jobId': jobId,
        'taskId': resolvedTaskId,
        'workerId': workerId,
        'workerName': workerName,
        'taskTitle': taskTitle,
        'price': price,
      };
    } catch (e, stack) {
      _report(e, stack);
      final msg = e.toString().replaceFirst('Exception: ', '');
      return {'ok': false, 'message': msg.isEmpty ? firestoreMessage(e) : msg};
    }
  }

  @override
  Future<void> updateOfferStatus({
    required String offerId,
    required String status,
  }) =>
      _run(() async {
        final uid = _uid;
        if (uid == null || offerId.isEmpty) return;
        final ref = _db.collection('offers').doc(offerId);
        final snap = await ref.get();
        if (!snap.exists) return;
        final data = snap.data();
        if (data == null) return;
        // Only the task owner can accept/reject offers for their task.
        if (data['taskOwnerId'] != uid) return;
        await ref.update({'status': status});
      });

  @override
  Future<void> deleteOffersForTask(String taskTitle) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final snapshot = await _db
            .collection('offers')
            .where('taskOwnerId', isEqualTo: uid)
            .get();
        final batch = _db.batch();
        for (final doc in snapshot.docs) {
          if ((doc.data()['taskTitle'] ?? '').toString() == taskTitle) {
            batch.delete(doc.reference);
          }
        }
        await batch.commit();
      });

  String _savedJobDocId(String title) => Uri.encodeComponent('${_uid ?? ''}_$title');

  @override
  Future<void> saveJob(Map<String, String> job) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final title = job['title'] ?? '';
        if (title.isEmpty) return;
        await _db.collection('savedJobs').doc(_savedJobDocId(title)).set({
          'ownerId': uid,
          'title': title,
          'data': job,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      });

  @override
  Future<void> removeSavedJob(String title) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        await _db.collection('savedJobs').doc(_savedJobDocId(title)).delete();
      });

  @override
  Future<List<Map<String, String>>> getSavedJobs() async {
    final uid = _uid;
    if (uid == null) return [];
    try {
      final snapshot = await _db
          .collection('savedJobs')
          .where('ownerId', isEqualTo: uid)
          .get();
      final items = <Map<String, String>>[];
      for (final doc in snapshot.docs) {
        final data = stringMap(doc.data()['data']);
        if (data.isNotEmpty) items.add(data);
      }
      return items;
    } catch (e, stack) {
      _report(e, stack);
      return [];
    }
  }

  @override
  Future<bool> isJobSaved(String title) async {
    final uid = _uid;
    if (uid == null) return false;
    try {
      final doc = await _db.collection('savedJobs').doc(_savedJobDocId(title)).get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }
}
