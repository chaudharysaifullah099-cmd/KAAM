import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../auth/session.dart';
import '../backend/worker_approval_backend_api.dart';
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

  /// Safe worker registration bootstrap fields. Never grants approval.
  /// Used for new worker registration/profile bootstrap so workers start pending.
  static Map<String, Object?> workerRegistrationBootstrapFields(
    Map<String, dynamic> existingData, {
    int? nowMs,
  }) {
    final approvalRaw = (existingData['workerApprovalStatus'] ?? '').toString().trim().toLowerCase();
    final verificationRaw = (existingData['verificationStatus'] ?? '').toString().trim().toLowerCase();
    const reviewedOrPending = {'pending', 'approved', 'rejected', 'verified'};
    final hasReviewedState = reviewedOrPending.contains(approvalRaw) || reviewedOrPending.contains(verificationRaw);
    final out = <String, Object?>{};
    if (!hasReviewedState) {
      out['workerApprovalStatus'] = 'pending';
      out['workerApproved'] = false;
      out['verificationStatus'] = 'pending';
      out['workerApprovalReason'] = '';
      out['workerApprovalRequestedAt'] = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    } else {
      if (!existingData.containsKey('workerApproved')) out['workerApproved'] = false;
      if (approvalRaw.isEmpty && !existingData.containsKey('workerApprovalStatus')) {
        out['workerApprovalStatus'] = 'pending';
      }
    }
    return out;
  }

  static bool isPermissionDenied(Object error) {
    if (error is FirebaseException) {
      return error.code == 'permission-denied';
    }
    final text = error.toString().toLowerCase();
    return text.contains('permission-denied') ||
        text.contains('permission denied') ||
        text.contains('permission_denied');
  }

  static const String staleWorkerApprovalTokenMessage =
      'Your worker approval may not be active in this session yet. Please sign out and sign in again, or contact Admin if the issue continues.';

  /// Runs [query]. On permission-denied, performs [forceRefreshToken] once then retries [query] once.
  /// Never retries more than once.
  static Future<T> runOpenTaskQueryWithTokenRefreshRetry<T>({
    required Future<T> Function() query,
    required Future<void> Function() forceRefreshToken,
    bool Function(Object error) isDenied = isPermissionDenied,
  }) async {
    try {
      return await query();
    } catch (e) {
      if (!isDenied(e)) rethrow;
      await forceRefreshToken();
      return await query(); // single retry; any error propagates
    }
  }

  static bool shouldForceRefreshWorkerApprovalToken({
    required bool sessionWorkerApproved,
    required bool? tokenWorkerApprovedClaim,
  }) {
    return sessionWorkerApproved && tokenWorkerApprovedClaim != true;
  }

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
    final uid = _uid;
    final docs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    final seen = <String>{};

    void addDocs(QuerySnapshot<Map<String, dynamic>> snap) {
      for (final doc in snap.docs) {
        if (seen.add(doc.id)) docs.add(doc);
      }
    }

    if (uid != null && uid.isNotEmpty) {
      // Bounded, participant-scoped reads (compatible with tightened rules).
      final ownerSnap = await _db
          .collection('jobs')
          .where('ownerId', isEqualTo: uid)
          .limit(100)
          .get();
      addDocs(ownerSnap);
      final clientSnap = await _db
          .collection('jobs')
          .where('clientId', isEqualTo: uid)
          .limit(100)
          .get();
      addDocs(clientSnap);
      final workerSnap = await _db
          .collection('jobs')
          .where('workerId', isEqualTo: uid)
          .limit(100)
          .get();
      addDocs(workerSnap);
    }

    docs.sort((a, b) => createdAt(b).compareTo(createdAt(a)));
    final jobs = <Map<String, String>>[];
    final applied = <String>{};

    for (final doc in docs) {
      final data = doc.data();
      final owner = data['ownerId'] as String?;
      if (uid == null || (owner != null && owner != uid && data['clientId'] != uid && data['workerId'] != uid)) {
        continue;
      }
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
      final raw = doc.data();
      final item = stringMap(raw['data']);
      if (item.isNotEmpty) {
        item.putIfAbsent('id', () => doc.id);
        item.putIfAbsent('workerId', () => doc.id);
        for (final key in [
          'hourlyRate', 'rate', 'experience', 'rating', 'reviewCount',
          'portfolio', 'profileImageUrl', 'serviceCategories', 'isOnline',
          'verified', 'workerApproved', 'workerApprovalStatus', 'verificationStatus',
        ]) {
          if (!item.containsKey(key) && raw[key] != null) {
            item[key] = raw[key].toString();
          }
        }
        // Server-authoritative verified flag at top-level always wins over inner data.
        if (raw['verified'] == true || raw['workerApproved'] == true) {
          item['verified'] = 'true';
        } else if (raw.containsKey('verified')) {
          item['verified'] = 'false';
        }
        if (raw['portfolioItems'] is List) {
          final urls = (raw['portfolioItems'] as List)
              .whereType<Map>()
              .map((m) => (m['imageUrl'] ?? '').toString().trim())
              .where((u) => u.isNotEmpty)
              .toList();
          if (urls.isNotEmpty) item['portfolioUrls'] = urls.join(',');
          final titles = (raw['portfolioItems'] as List)
              .whereType<Map>()
              .map((m) => (m['title'] ?? '').toString().trim())
              .where((t) => t.isNotEmpty)
              .toList();
          if (titles.isNotEmpty && (item['portfolio'] ?? '').isEmpty) {
            item['portfolio'] = titles.join(', ');
          }
        }
        workers.add(item);
      }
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
      final data = doc.data();
      final item = stringMap(data['data']);
      if (item.isEmpty) continue;
      item['id'] = doc.id;
      if (data['reviewedUserId'] != null) {
        item['reviewedUserId'] = data['reviewedUserId'].toString();
      }
      if (data['rating'] != null) {
        item['rating'] = data['rating'].toString();
      }
      if (data['jobId'] != null) {
        item['jobId'] = data['jobId'].toString();
      }
      if (data['taskId'] != null) {
        item['taskId'] = data['taskId'].toString();
      }
      reviews.add(item);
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
          final serviceCategories = user['serviceCategories'];
          final portfolioRaw = user['portfolioItems'];
          final portfolioList = <Map<String, String>>[];
          if (portfolioRaw is List) {
            for (final entry in portfolioRaw) {
              if (entry is Map) {
                portfolioList.add(entry.map((k, v) => MapEntry(k.toString(), v.toString())));
              }
            }
          }
          final docsRaw = user['verificationDocs'];
          final docsList = <Map<String, String>>[];
          if (docsRaw is List) {
            for (final entry in docsRaw) {
              if (entry is Map) {
                docsList.add(entry.map((k, v) => MapEntry(k.toString(), v.toString())));
              }
            }
          }
          final availRaw = user['availability'];
          UserSession.saveProfile(
            city: user['city'] as String?,
            bio: user['bio'] as String?,
            workPreference: user['workPreference'] as String?,
            skills: skills is List
                ? skills.map((s) => s.toString()).toSet()
                : null,
            profileImageUrl: (user['profileImageUrl'] ?? '').toString(),
            experience: (user['experience'] ?? '').toString(),
            hourlyRate: (user['hourlyRate'] ?? '').toString(),
            serviceCategories: serviceCategories is List
                ? serviceCategories.map((c) => c.toString()).toSet()
                : null,
            portfolioItems: portfolioRaw is List ? portfolioList : null,
            verificationDocs: docsRaw is List ? docsList : null,
            isOnline: user['isOnline'] is bool ? user['isOnline'] as bool : null,
            availability: availRaw is Map ? Map<String, dynamic>.from(availRaw) : null,
            lat: user['lat'] is num ? (user['lat'] as num).toDouble() : null,
            lng: user['lng'] is num ? (user['lng'] as num).toDouble() : null,
          );
          final status = user['verificationStatus'] as String?;
          if (status != null && status.isNotEmpty) {
            appState.verificationStatus = status;
          }
          final accountStatus = user['accountStatus'] as String?;
          if (accountStatus != null && accountStatus.isNotEmpty) {
            UserSession.accountStatus = accountStatus;
          }
          UserSession.accountStatusReason =
              (user['accountStatusReason'] ?? user['suspensionReason'] ?? '').toString().trim();
          final approval = (user['workerApprovalStatus'] ?? user['verificationStatus'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          if (approval.isNotEmpty) {
            UserSession.workerApprovalStatus = approval;
          } else if ((user['role'] ?? '').toString().toLowerCase() == 'worker') {
            UserSession.workerApprovalStatus = 'not_requested';
          }
          final approvalReason = (user['workerApprovalReason'] ?? user['rejectionReason'] ?? '').toString().trim();
          UserSession.workerApprovalReason = approvalReason;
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
        user['bio'] = UserSession.bio;
        if (UserSession.skills.isNotEmpty) {
          user['skills'] = UserSession.skills.toList();
        }
        user['workPreference'] = UserSession.workPreference;
        user['profileImageUrl'] = UserSession.profileImageUrl;
        user['experience'] = UserSession.experience;
        user['hourlyRate'] = UserSession.hourlyRate;
        user['serviceCategories'] = UserSession.serviceCategories.toList();
        user['portfolioItems'] = UserSession.portfolioItems;
        user['verificationDocs'] = UserSession.verificationDocs;
        user['isOnline'] = UserSession.isOnline;
        user['availability'] = UserSession.availability;
        if (UserSession.lat != null) user['lat'] = UserSession.lat;
        if (UserSession.lng != null) user['lng'] = UserSession.lng;
        final ref = _db.collection('users').doc(uid);
        final existing = await ref.get();
        final existingData = existing.data() ?? const <String, dynamic>{};
        final hasVerification = existingData.containsKey('verificationStatus');
        final isWorkerRole = UserSession.role == 'worker';
        if (isWorkerRole) {
          user.addAll(workerRegistrationBootstrapFields(existingData));
          if (!existingData.containsKey('language')) user['language'] = appState.language;
          if (!existingData.containsKey('toggles')) {
            user['toggles'] = Map<String, bool>.from(appState.toggles);
          }
        } else {
          if (!existing.exists || !hasVerification) {
            user['verificationStatus'] = appState.verificationStatus;
            user['language'] = appState.language;
            user['toggles'] = Map<String, bool>.from(appState.toggles);
          }
        }
        await ref.set(user, SetOptions(merge: true));

        if (UserSession.isWorker && UserSession.name.isNotEmpty) {
          final initials = UserSession.initials;
          final workerRef = _db.collection('workers').doc(uid);
          final existingWorker = await workerRef.get();
          final existingWorkerData = (existingWorker.data() ?? const <String, dynamic>{});
          final existingWorkerInner = (existingWorkerData['data'] is Map)
              ? Map<String, dynamic>.from(existingWorkerData['data'] as Map)
              : const <String, dynamic>{};
          final existingTasks = (existingWorkerInner['tasks'] ?? '').toString().trim();
          final existingScore = (existingWorkerInner['score'] ?? '').toString().trim();
          await workerRef.set({
            'data': {
              'id': uid,
              'workerId': uid,
              'initials': initials,
              'name': UserSession.name,
              'role': UserSession.skills.isNotEmpty
                  ? UserSession.skills.first
                  : 'Worker',
              'category': UserSession.skills.isNotEmpty
                  ? UserSession.skills.first
                  : 'Other',
              // Preserve existing stats; new workers start at zero.
              'score': existingScore.isEmpty ? '0' : existingScore,
              'tasks': existingTasks.isEmpty ? '0' : existingTasks,
              'city': UserSession.city,
              'bio': UserSession.bio,
              'skills': UserSession.skills.join(', '),
              'workPreference': UserSession.workPreference,
              'profileImageUrl': UserSession.profileImageUrl,
              'experience': UserSession.experience,
              'hourlyRate': UserSession.hourlyRate,
              'rate': UserSession.hourlyRate,
              'serviceCategories': UserSession.serviceCategories.join(', '),
              'isOnline': UserSession.isOnline.toString(),
              if (UserSession.lat != null) 'lat': UserSession.lat.toString(),
              if (UserSession.lng != null) 'lng': UserSession.lng.toString(),
              'portfolio': UserSession.portfolioItems
                  .map((p) => (p['title'] ?? '').trim())
                  .where((t) => t.isNotEmpty)
                  .join(', '),
            },
            'portfolioItems': UserSession.portfolioItems,
            'isOnline': UserSession.isOnline,
            'profileImageUrl': UserSession.profileImageUrl,
            'experience': UserSession.experience,
            'hourlyRate': UserSession.hourlyRate,
            'serviceCategories': UserSession.serviceCategories.toList(),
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
        final requestedId = (task['taskId'] ?? task['docId'] ?? '').trim();
        final taskId = requestedId.isNotEmpty
            ? requestedId
            : _db.collection('tasks').doc().id;
        final now = DateTime.now().millisecondsSinceEpoch;
        final clientRef = _db.collection('tasks').doc(taskId);
        final openRef = _db.collection('tasks').doc('${taskId}_open');

        // Duplicate-safety: if a caller reuses an explicit taskId, do not overwrite an existing task.
        if (requestedId.isNotEmpty) {
          final existing = await clientRef.get();
          if (existing.exists) return;
        }

        final data = <String, String>{
          ...task,
          'taskId': taskId,
          'docId': taskId,
          'ownerId': uid,
        };
        final batch = _db.batch();
        batch.set(clientRef, {
          'kind': 'client',
          'taskId': taskId,
          'ownerId': uid,
          'data': data,
          'title': task['title'] ?? '',
          'status': 'Open',
          'approvalStatus': 'not_required',
          'createdAt': now,
          'updatedAt': now,
        });
        batch.set(openRef, {
          'kind': 'open',
          'taskId': taskId,
          'ownerId': uid,
          'data': {
            'taskId': taskId,
            'title': task['title'] ?? '',
            'category': task['category'] ?? 'Other',
            'due': (task['deadline'] ?? '').isNotEmpty ? 'Due ${task['deadline']}' : 'Due soon',
            'price': (task['budget'] ?? '').replaceAll(RegExp(r'[^0-9]'), ''),
            'where': task['location'] ?? ((task['workType'] ?? 'Remote') == 'Remote' ? 'Remote' : ''),
            'mode': task['workType'] ?? 'Remote',
            'km': '',
            'client': (task['client'] ?? UserSession.name).toString(),
            'ownerId': uid,
            'posted': 'Just now',
            'description': task['description'] ?? '',
          },
          'title': task['title'] ?? '',
          'status': 'Open',
          'approvalStatus': 'not_required',
          'createdAt': now,
          'updatedAt': now,
        });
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
        if (uid == null || taskId.isEmpty) {
          throw Exception('Task update requires a signed-in owner.');
        }
        // Trusted callable enforces ownership/state/re-review and mirror sync.
        final res = await editTask(taskId: taskId, changes: changes);
        if (res['ok'] != true) {
          throw Exception((res['message'] ?? 'Could not update task.').toString());
        }
      });

  @override
  Future<void> deleteTaskById(String taskId) => _run(() async {
        if (_uid == null || taskId.isEmpty) {
          throw Exception('Task delete requires a signed-in owner.');
        }
        // Safe lifecycle path: use cancelTask callable (prevents orphaned mirrors/jobs/offers).
        final res = await cancelTask(taskId);
        if (res['ok'] != true) {
          throw Exception((res['message'] ?? 'Could not delete/cancel task.').toString());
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
        // Disabled: earnings/payment records are server/admin-authoritative.
        // Firestore rules deny client earnings writes; this method is intentionally a no-op.
        return;
      });

  @override
  Future<Map<String, dynamic>> addReview(Map<String, String> review) async {
    final uid = _uid;
    if (uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    final jobId = (review['jobId'] ?? '').trim();
    final rating = int.tryParse((review['rating'] ?? '').trim()) ?? 0;
    final text = (review['text'] ?? '').trim();
    if (jobId.isEmpty) return {'ok': false, 'message': 'Job reference is required for a review.'};
    if (rating < 1 || rating > 5) return {'ok': false, 'message': 'Rating must be between 1 and 5.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('submitReview');
      final res = await callable.call(<String, dynamic>{
        'jobId': jobId,
        'rating': rating,
        'text': text,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Review submitted.').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not submit review.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  static String deterministicChatIdForParticipants(List<String> participantIds) {
    final ids = participantIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return 'chat_${ids.join('_')}';
  }

  @override
  Future<void> addChatMessage(String key, Map<String, String> message, {List<String> participantIds = const []}) => _run(() async {
        final uid = _uid;
        if (uid == null) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'unauthenticated', message: 'You must be signed in.');
        }
        final text = (message['text'] ?? '').toString().trim();
        if (text.isEmpty) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'invalid-argument', message: 'Message cannot be empty.');
        }
        if (text.length > 2000) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'invalid-argument', message: 'Message is too long.');
        }
        final participants = <String>{
          uid,
          ...participantIds.where((e) => e.trim().isNotEmpty),
        }.map((e) => e.trim()).toSet().toList()..sort();
        // Security: do not create/write chats without explicit participant membership.
        if (participants.length != 2 || !participants.contains(uid)) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'failed-precondition',
            message: 'A valid other participant is required to start chat.',
          );
        }
        final other = participants.firstWhere((p) => p != uid, orElse: () => '');
        if (other.isEmpty || other == uid) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'failed-precondition', message: 'A valid other participant is required.');
        }
        // Deterministic UID-based chat identity prevents duplicate conversations.
        final chat = _db.collection('chats').doc(deterministicChatIdForParticipants(participants));
        final chatSnap = await chat.get();
        if (!chatSnap.exists) {
          final allowed = await _hasJobRelationship(other);
          if (!allowed) {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
              message: 'Chat is available only for users with an assigned job relationship.',
            );
          }
        } else {
          final data = chatSnap.data();
          final existingParticipants = (data?['participants'] is List)
              ? (data!['participants'] as List).map((e) => e.toString()).toSet()
              : <String>{};
          if (!existingParticipants.contains(uid) || !existingParticipants.contains(other)) {
            throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'You do not have access to this conversation.');
          }
        }

        final now = DateTime.now().millisecondsSinceEpoch;
        final clientMessageId = (message['clientMessageId'] ?? '').toString().trim();
        final msgRef = clientMessageId.isNotEmpty
            ? chat.collection('messages').doc(clientMessageId)
            : chat.collection('messages').doc();
        if (clientMessageId.isNotEmpty) {
          final existingMsg = await msgRef.get();
          if (existingMsg.exists) {
            return; // idempotent retry: do not duplicate message/unread increment
          }
        }

        final chatData = <String, Object?>{
          'updatedAt': now,
          'lastMessageAt': now,
          'lastMessage': text,
          'lastSenderId': uid,
          'participants': participants,
          'participantIds': participants, // compatibility alias
          'chatType': 'direct',
          // Merge updates the unreadBy/lastReadBy/typingBy maps.
          'unreadBy': {
            uid: 0,
            other: FieldValue.increment(1),
          },
          'lastReadBy': {
            uid: now,
          },
          'typingBy': {
            uid: null,
          },
        };
        final batch = _db.batch();
        batch.set(chat, chatData, SetOptions(merge: true));
        batch.set(msgRef, {
          'data': {...message, 'text': text},
          'text': text,
          'senderId': uid,
          'createdAt': now,
          'type': 'text',
        });
        await batch.commit();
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
  Future<void> addOffer(Map<String, String> offer) async {
    // Legacy-compatible wrapper; secure path is submitOffer callable.
    await submitOffer(offer);
  }

  @override
  Future<Map<String, dynamic>> submitOffer(Map<String, String> offer) async {
    final uid = _uid;
    if (uid == null) {
      return {'ok': false, 'message': 'You must be signed in.'};
    }
    final taskId = (offer['taskId'] ?? offer['taskID'] ?? '').trim();
    final price = (offer['price'] ?? '').trim();
    final message = (offer['message'] ?? '').trim();
    final workerName = (offer['workerName'] ?? (UserSession.name.isEmpty ? 'Worker' : UserSession.name)).trim();
    if (taskId.isEmpty) {
      return {'ok': false, 'message': 'Task reference is missing. Please refresh and try again.'};
    }
    if (price.isEmpty) {
      return {'ok': false, 'message': 'Offer amount is required.'};
    }
    if (message.length < 10) {
      return {'ok': false, 'message': 'Offer message must be at least 10 characters.'};
    }
    Future<Map<String, dynamic>> callOnce() async {
      if (WorkerApprovalBackendApi.instance.isConfigured) {
        final data = await WorkerApprovalBackendApi.instance.submitOffer(
          taskId: taskId,
          price: price,
          message: message,
          workerName: workerName,
        );
        return {
          'ok': data['ok'] == true,
          'message': (data['message'] ?? 'Offer submitted.').toString(),
          'offerId': (data['offerId'] ?? '').toString(),
          'taskId': (data['taskId'] ?? taskId).toString(),
          'status': (data['status'] ?? 'Pending').toString(),
        };
      }
      final callable = FirebaseFunctions.instance.httpsCallable('submitOffer');
      final res = await callable.call(<String, dynamic>{
        'taskId': taskId,
        'price': price,
        'message': message,
        'workerName': workerName,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {
        'ok': data['ok'] == true,
        'message': (data['message'] ?? 'Offer submitted.').toString(),
        'offerId': (data['offerId'] ?? '').toString(),
        'taskId': (data['taskId'] ?? taskId).toString(),
        'status': (data['status'] ?? 'Pending').toString(),
      };
    }
    try {
      return await callOnce();
    } on WorkerApprovalApiException catch (e) {
      // WorkerApprovalBackendApi.submitOffer() already does a bounded
      // force-refresh + retry-once for stale-token/claim cases.
      return {'ok': false, 'message': e.message};
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.message ?? '').toLowerCase();
      final code = e.code.toLowerCase();
      final isBlockedState = msg.contains('not approved by admin') ||
          msg.contains('not active') ||
          msg.contains('requires reconciliation') ||
          msg.contains('suspended') ||
          msg.contains('pending') ||
          msg.contains('rejected');
      final staleClaim = msg.contains('inconsistent') || (msg.contains('sign in again') && msg.contains('approval'));
      final staleAuth = code == 'unauthenticated';
      if (!isBlockedState && (staleClaim || staleAuth)) {
        try {
          await FirebaseAuth.instance.currentUser?.getIdToken(true); // refresh stale token/claim once
          return await callOnce();
        } on FirebaseFunctionsException catch (e2) {
          final m2 = e2.message ?? 'Could not submit offer.';
          return {'ok': false, 'message': '$m2 If you were just approved, please sign out and sign in again.'};
        }
      }
      return {'ok': false, 'message': e.message ?? 'Could not submit offer.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> requestWorkerVerification() async {
    final uid = _uid;
    if (uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      if (WorkerApprovalBackendApi.instance.isConfigured) {
        final data = await WorkerApprovalBackendApi.instance.requestWorkerVerification();
        return {
          'ok': data['ok'] == true,
          'status': (data['status'] ?? '').toString(),
          'message': (data['message'] ?? 'Verification requested.').toString(),
        };
      }
      final callable = FirebaseFunctions.instance.httpsCallable('requestWorkerVerification');
      final res = await callable.call(<String, dynamic>{});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'status': (data['status'] ?? '').toString(), 'message': (data['message'] ?? 'Verification requested.').toString()};
    } on WorkerApprovalApiException catch (e) {
      return {'ok': false, 'message': e.message};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not request verification.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> withdrawOffer(String offerId) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('withdrawOffer');
      final res = await callable.call(<String, dynamic>{'offerId': offerId});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Offer withdrawn.').toString(), 'status': (data['status'] ?? 'Withdrawn').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not withdraw offer.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> updateOffer({
    required String offerId,
    required String price,
    required String message,
  }) async {
    final uid = _uid;
    if (uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    final id = offerId.trim();
    final cleanedPrice = price.replaceAll(',', '').trim();
    final parsedPrice = num.tryParse(cleanedPrice);
    final trimmedMessage = message.trim();
    if (id.isEmpty) {
      return {'ok': false, 'message': 'Offer ID is missing.'};
    }
    if (parsedPrice == null || parsedPrice <= 0) {
      return {'ok': false, 'message': 'Enter a valid offer amount.'};
    }
    if (trimmedMessage.length < 10) {
      return {'ok': false, 'message': 'Offer message must be at least 10 characters.'};
    }
    try {
      final ref = _db.collection('offers').doc(id);
      final snap = await ref.get();
      if (!snap.exists) {
        return {'ok': false, 'message': 'Offer not found.'};
      }
      final data = snap.data() ?? const <String, dynamic>{};
      if ((data['workerId'] ?? '').toString() != uid) {
        return {'ok': false, 'message': 'You can only edit your own offers.'};
      }
      if ((data['status'] ?? 'Pending').toString() != 'Pending') {
        return {'ok': false, 'message': 'Only pending offers can be edited.'};
      }
      // Matches firestore.rules offerWorkerUpdateAllowed(): only price, message, updatedAt.
      await ref.update({
        'price': cleanedPrice,
        'message': trimmedMessage,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
      return {'ok': true, 'message': 'Offer updated.', 'offerId': id, 'price': cleanedPrice, 'status': 'Pending'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<List<Map<String, String>>> getReviewsForWorker(String workerId) async {
    final target = workerId.trim();
    if (target.isEmpty) return [];
    try {
      final snap = await _db
          .collection('reviews')
          .where('reviewedUserId', isEqualTo: target)
          .get();
      final docs = snap.docs.toList()
        ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
      return docs.map((doc) {
        final data = doc.data();
        final nested = (data['data'] is Map)
            ? Map<String, dynamic>.from(data['data'] as Map)
            : const <String, dynamic>{};
        return <String, String>{
          'id': doc.id,
          'reviewedUserId': (data['reviewedUserId'] ?? '').toString(),
          'reviewerId': (data['reviewerId'] ?? data['authorId'] ?? '').toString(),
          'name': (data['reviewerName'] ?? nested['name'] ?? 'Client').toString(),
          'task': (data['taskTitle'] ?? nested['task'] ?? '').toString(),
          'text': (data['text'] ?? nested['text'] ?? '').toString(),
          'rating': (data['rating'] ?? nested['rating'] ?? '').toString(),
          'jobId': (data['jobId'] ?? '').toString(),
          'taskId': (data['taskId'] ?? '').toString(),
          'createdAt': (data['createdAt'] ?? '').toString(),
        };
      }).toList();
    } catch (e, stack) {
      _report(e, stack);
      return [];
    }
  }

  @override
  Future<Map<String, dynamic>> cancelTask(String taskId) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('cancelTask');
      final res = await callable.call(<String, dynamic>{'taskId': taskId});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Task cancelled.').toString(), 'status': (data['status'] ?? 'Cancelled').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not cancel task.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> reopenTask(String taskId) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('reopenTask');
      final res = await callable.call(<String, dynamic>{'taskId': taskId});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Task reopened.').toString(), 'status': (data['status'] ?? 'Open').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not reopen task.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> editTask({required String taskId, required Map<String, String> changes}) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    if (taskId.trim().isEmpty) return {'ok': false, 'message': 'Task ID is missing.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('editTask');
      final payload = <String, dynamic>{
        'taskId': taskId.trim(),
        'title': (changes['title'] ?? '').trim(),
        'description': (changes['description'] ?? '').trim(),
        'category': (changes['category'] ?? '').trim(),
        'budget': (changes['budget'] ?? '').trim(),
        'location': (changes['location'] ?? '').trim(),
        'deadline': (changes['deadline'] ?? '').trim(),
        'workType': (changes['workType'] ?? '').trim(),
      };
      final res = await callable.call(payload);
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Task updated.').toString(), 'status': (data['status'] ?? '').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not update task.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> createReport({required String targetType, required String targetId, required String reason, String details = ''}) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('createReport');
      final res = await callable.call(<String, dynamic>{'targetType': targetType, 'targetId': targetId, 'reason': reason, 'details': details});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Report submitted.').toString(), 'reportId': (data['reportId'] ?? '').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not submit report.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> createDispute({required String taskId, required String reason, String details = ''}) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('createDispute');
      final res = await callable.call(<String, dynamic>{'taskId': taskId, 'reason': reason, 'details': details});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Dispute submitted.').toString(), 'disputeId': (data['disputeId'] ?? '').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not submit dispute.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMyDisputes({int limit = 50}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('disputes')
        .where('reporterId', isEqualTo: uid)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final items = snap.docs.map((d) {
        final data = d.data();
        return <String, dynamic>{
          'id': d.id,
          'taskId': (data['taskId'] ?? '').toString(),
          'jobId': (data['jobId'] ?? '').toString(),
          'reason': (data['reason'] ?? '').toString(),
          'details': (data['details'] ?? '').toString(),
          'status': (data['status'] ?? 'open').toString(),
          'resolution': (data['resolution'] ?? '').toString(),
          'createdAt': data['createdAt'],
          'updatedAt': data['updatedAt'],
        };
      }).toList();
      items.sort((a, b) {
        final ai = a['createdAt'] is num ? (a['createdAt'] as num).toInt() : 0;
        final bi = b['createdAt'] is num ? (b['createdAt'] as num).toInt() : 0;
        return bi.compareTo(ai);
      });
      return items;
    });
  }

  @override
  Future<Map<String, dynamic>> requestJobCompletion(
    String jobId, {
    String completionNote = '',
    List<String> proofUrls = const [],
  }) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('requestJobCompletion');
      final res = await callable.call(<String, dynamic>{
        'jobId': jobId,
        if (completionNote.trim().isNotEmpty) 'completionNote': completionNote.trim(),
        if (proofUrls.isNotEmpty) 'proofUrls': proofUrls,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Completion requested.').toString(), 'status': (data['status'] ?? '').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not request completion.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<String?> uploadCompletionProof({
    required String jobId,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    final uid = _uid;
    if (uid == null || jobId.trim().isEmpty) return null;
    try {
      final cleanExt = fileExtension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
      final ext = cleanExt.isEmpty ? 'jpg' : cleanExt;
      final fileName = 'proof_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final ref = FirebaseStorage.instance.ref().child('completion_proofs/$uid/${jobId.trim()}/$fileName');
      final task = await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await task.ref.getDownloadURL();
    } catch (e, stack) {
      _report(e, stack);
      return null;
    }
  }

  @override
  Future<String?> uploadProfileImage({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    final uid = _uid;
    if (uid == null) return null;
    try {
      final cleanExt = fileExtension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
      final ext = cleanExt.isEmpty ? 'jpg' : cleanExt;
      final fileName = 'avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final ref = FirebaseStorage.instance.ref().child('profile_images/$uid/$fileName');
      final task = await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await task.ref.getDownloadURL();
    } catch (e, stack) {
      _report(e, stack);
      return null;
    }
  }

  @override
  Future<String?> uploadPortfolioImage({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    final uid = _uid;
    if (uid == null) return null;
    try {
      final cleanExt = fileExtension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
      final ext = cleanExt.isEmpty ? 'jpg' : cleanExt;
      final fileName = 'work_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final ref = FirebaseStorage.instance.ref().child('portfolio_images/$uid/$fileName');
      final task = await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await task.ref.getDownloadURL();
    } catch (e, stack) {
      _report(e, stack);
      return null;
    }
  }

  @override
  Future<String?> uploadVerificationDoc({
    required String docType,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    final uid = _uid;
    if (uid == null) return null;
    try {
      final cleanType = docType.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_').toLowerCase();
      final cleanExt = fileExtension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
      final ext = cleanExt.isEmpty ? 'jpg' : cleanExt;
      final fileName = '${cleanType}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final ref = FirebaseStorage.instance.ref().child('verification_docs/$uid/$fileName');
      final task = await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await task.ref.getDownloadURL();
    } catch (e, stack) {
      _report(e, stack);
      return null;
    }
  }

  @override
  Future<void> saveAvailability({
    required bool isOnline,
    Map<String, dynamic>? availability,
  }) =>
      _run(() async {
        final uid = _uid;
        if (uid == null) return;
        UserSession.isOnline = isOnline;
        if (availability != null) {
          UserSession.availability = Map<String, dynamic>.from(availability);
        }
        final patch = <String, Object?>{
          'isOnline': isOnline,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        };
        if (availability != null) patch['availability'] = availability;
        await _db.collection('users').doc(uid).set(patch, SetOptions(merge: true));
        if (UserSession.isWorker) {
          await _db.collection('workers').doc(uid).set({
            'isOnline': isOnline,
            'data': {'isOnline': isOnline.toString()},
            'updatedAt': DateTime.now().millisecondsSinceEpoch,
          }, SetOptions(merge: true));
        }
        appState.markChanged();
      });

  @override
  Future<Map<String, dynamic>> startJob(String jobId) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('startJob');
      final res = await callable.call(<String, dynamic>{'jobId': jobId});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Work started.').toString(), 'status': (data['status'] ?? '').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not start work.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> confirmJobCompletion(String jobId) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('confirmJobCompletion');
      final res = await callable.call(<String, dynamic>{'jobId': jobId});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {'ok': data['ok'] == true, 'message': (data['message'] ?? 'Job completed.').toString(), 'status': (data['status'] ?? '').toString()};
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not confirm completion.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  Map<String, String> _offerFromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data() ?? {};
    return {
      'id': d.id,
      'offerId': d.id,
      'taskId': (data['taskId'] ?? '').toString(),
      'taskTitle': (data['taskTitle'] ?? '').toString(),
      'taskOwnerId': (data['taskOwnerId'] ?? '').toString(),
      'workerId': (data['workerId'] ?? '').toString(),
      'workerName': (data['workerName'] ?? '').toString(),
      'price': (data['price'] ?? '').toString(),
      'message': (data['message'] ?? '').toString(),
      'status': (data['status'] ?? 'Pending').toString(),
    };
  }

  /// Maps a Firestore `tasks` document (either `client` or worker-visible `open`
  /// mirror) into the unified map shape used across client and worker screens.
  static Map<String, String> mapTaskDocData(String docId, Map<String, dynamic> data) {
    final nested = (data['data'] is Map)
        ? Map<String, dynamic>.from(data['data'] as Map)
        : const <String, dynamic>{};

    String pick(List<Object?> candidates) {
      for (final c in candidates) {
        final s = (c ?? '').toString().trim();
        if (s.isNotEmpty) return s;
      }
      return '';
    }

    final status = pick([data['status'], nested['status']]).isEmpty
        ? 'Open'
        : pick([data['status'], nested['status']]);
    final price = pick([data['price'], nested['price'], data['budget'], nested['budget']]);
    final budget = pick([data['budget'], nested['budget'], data['price'], nested['price']]);
    final mode = pick([data['mode'], nested['mode'], data['workType'], nested['workType']]);
    final workType = pick([data['workType'], nested['workType'], data['mode'], nested['mode']]);
    final deadline = pick([data['deadline'], nested['deadline']]);
    final due = pick([
      data['due'],
      nested['due'],
      deadline.isNotEmpty ? 'Due $deadline' : '',
    ]);
    final where = pick([
      data['where'],
      nested['where'],
      data['location'],
      nested['location'],
      mode == 'Remote' ? 'Remote' : '',
    ]);
    final location = pick([data['location'], nested['location'], data['where'], nested['where']]);
    final client = pick([data['client'], nested['client'], data['clientName'], nested['clientName']]);
    String posted = pick([data['posted'], nested['posted']]);
    if (posted.isEmpty) {
      final created = data['createdAt'];
      if (created is int && created > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(created).toLocal();
        posted = 'Posted ${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      }
    }

    return {
      'id': docId,
      'docId': docId,
      'taskId': pick([data['taskId'], nested['taskId'], docId]),
      'ownerId': pick([data['ownerId'], nested['ownerId']]),
      'title': pick([data['title'], nested['title']]),
      'category': pick([data['category'], nested['category']]),
      'budget': budget,
      'price': price,
      'status': status,
      'info': pick([
        data['info'],
        nested['info'],
        status == 'Pending Admin Approval'
            ? 'Waiting for admin approval'
            : (status == 'Rejected' ? 'Rejected by admin' : ''),
      ]),
      'action': pick([
        data['action'],
        nested['action'],
        status == 'Open' ? 'View Offers' : 'View',
      ]),
      'location': location,
      'where': where,
      'deadline': deadline,
      'due': due,
      'workType': workType,
      'mode': mode,
      'km': pick([data['km'], nested['km']]),
      'lat': pick([data['lat'], nested['lat']]),
      'lng': pick([data['lng'], nested['lng']]),
      'createdAt': pick([data['createdAt'], nested['createdAt']]),
      'client': client,
      'posted': posted,
      'description': pick([data['description'], nested['description']]),
      'imagePath': pick([data['imagePath'], nested['imagePath']]),
      'workerId': pick([data['workerId']]),
      'clientId': pick([data['clientId'], data['ownerId'], nested['ownerId']]),
      'jobId': pick([data['jobId']]),
      'taskApprovalReason': pick([data['taskApprovalReason']]),
      'approvalStatus': pick([data['approvalStatus']]),
    };
  }

  Map<String, String> _taskFromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    return mapTaskDocData(d.id, d.data() ?? const <String, dynamic>{});
  }

  Map<String, String> _jobFromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data() ?? {};
    final nested = (data['data'] is Map) ? Map<String, dynamic>.from(data['data'] as Map) : const <String, dynamic>{};
    return {
      'id': d.id,
      'jobId': d.id,
      'docId': d.id,
      'taskId': (data['taskId'] ?? nested['taskId'] ?? '').toString(),
      'offerId': (data['offerId'] ?? '').toString(),
      'clientId': (data['clientId'] ?? '').toString(),
      'ownerId': (data['ownerId'] ?? data['clientId'] ?? '').toString(),
      'workerId': (data['workerId'] ?? '').toString(),
      'title': (data['title'] ?? data['taskTitle'] ?? nested['title'] ?? '').toString(),
      'worker': (data['workerName'] ?? nested['worker'] ?? '').toString(),
      'client': (data['clientName'] ?? nested['client'] ?? '').toString(),
      'status': (data['status'] ?? nested['status'] ?? 'In Progress').toString(),
      'price': (data['price'] ?? '').toString(),
      'amount': (data['amount'] ?? nested['amount'] ?? '').toString(),
      'info': (data['info'] ?? nested['info'] ?? '').toString(),
      'subtitle': (data['subtitle'] ?? nested['subtitle'] ?? '').toString(),
      'action': (data['action'] ?? nested['action'] ?? '').toString(),
      'rating': (data['rating'] ?? nested['rating'] ?? '').toString(),
      'review': (data['review'] ?? nested['review'] ?? '').toString(),
      'imagePath': (data['imagePath'] ?? nested['imagePath'] ?? '').toString(),
      'trackingStatus': (data['trackingStatus'] ?? '').toString(),
      'trackingNote': (data['trackingNote'] ?? '').toString(),
      'etaMinutes': data['etaMinutes'] != null ? data['etaMinutes'].toString() : '',
      'completionNote': (data['completionNote'] ?? '').toString(),
      'completionProofUrls': data['completionProofUrls'] is List
          ? (data['completionProofUrls'] as List).map((e) => e.toString()).where((u) => u.trim().isNotEmpty).join(',')
          : '',
    };
  }

  @override
  Future<List<Map<String, String>>> getMyTasks() async {
    final uid = _uid;
    if (uid == null) return [];
    final snap = await _db.collection('tasks').where('ownerId', isEqualTo: uid).get();
    final items = snap.docs
        .map(_taskFromDoc)
        .where((t) {
          // Hide worker-visible mirror duplicates from owner's task list.
          final id = (t['id'] ?? '').toString();
          return !id.endsWith('_open');
        })
        .toList();
    items.sort((a, b) => b['id']!.compareTo(a['id']!));
    return items;
  }

  @override
  Future<List<Map<String, String>>> getOpenTasksForWorker() async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    if (user == null || uid == null) return [];
    // Re-check worker access before querying open tasks.
    if (!UserSession.canAccessWorkerPortal) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Worker admin approval is required before browsing tasks.',
      );
    }

    // Proactive refresh when local session says approved but token claim may be stale.
    try {
      final claim = await _workerApprovedClaim(user);
      if (shouldForceRefreshWorkerApprovalToken(
        sessionWorkerApproved: UserSession.isWorkerApproved,
        tokenWorkerApprovedClaim: claim,
      )) {
        await user.getIdToken(true);
      }
    } catch (_) {
      // If proactive refresh fails, continue to query; reactive retry handles permission-denied safely.
    }

    Future<List<Map<String, String>>> query() async {
      final snap = await _db
          .collection('tasks')
          .where('status', isEqualTo: 'Open')
          .where('kind', isEqualTo: 'open')
          .get();
      final items = snap.docs
          .map(_taskFromDoc)
          .where((t) => (t['ownerId'] ?? '') != uid)
          .toList();
      items.sort((a, b) => b['id']!.compareTo(a['id']!));
      return items;
    }

    try {
      return await runOpenTaskQueryWithTokenRefreshRetry<List<Map<String, String>>>(
        query: query,
        forceRefreshToken: () async {
          await user.getIdToken(true);
        },
      );
    } on FirebaseException catch (e) {
      if (isPermissionDenied(e)) {
        throw FirebaseException(
          plugin: e.plugin,
          code: 'permission-denied',
          message: staleWorkerApprovalTokenMessage,
        );
      }
      rethrow;
    }
  }

  Future<bool?> _workerApprovedClaim(User user) async {
    try {
      final token = await user.getIdTokenResult();
      final claim = token.claims?['workerApproved'];
      if (claim is bool) return claim;
      return null;
    } catch (_) {
      // If claim read fails, do not block; the query+retry path will handle permission-denied safely.
      return null;
    }
  }

  @override
  Future<List<Map<String, String>>> getMyOffers() async {
    final uid = _uid;
    if (uid == null) return [];
    final snap = await _db.collection('offers').where('workerId', isEqualTo: uid).get();
    final items = snap.docs.map(_offerFromDoc).toList();
    items.sort((a, b) => (b['id'] ?? '').compareTo(a['id'] ?? ''));
    return items;
  }

  @override
  Future<List<Map<String, String>>> getMyJobs() async {
    final uid = _uid;
    if (uid == null) return [];
    final snap = await _db.collection('jobs').where('workerId', isEqualTo: uid).get();
    final items = snap.docs.map(_jobFromDoc).toList();
    items.sort((a, b) => b['id']!.compareTo(a['id']!));
    return items;
  }

  @override
  Future<List<Map<String, String>>> getMyEarnings() async {
    final uid = _uid;
    if (uid == null) return [];
    final snap = await _db.collection('earnings').where('ownerId', isEqualTo: uid).get();
    final items = <Map<String, String>>[];
    for (final doc in snap.docs) {
      final data = doc.data();
      final nested = stringMap(data['data']);
      final status = (data['status'] ?? data['verificationStatus'] ?? nested['status'] ?? 'Pending').toString();
      final amountRaw = (data['amount'] ?? nested['amount'] ?? '').toString();
      final title = (data['title'] ?? nested['title'] ?? data['taskTitle'] ?? nested['taskTitle'] ?? 'Task payment').toString();
      final created = data['createdAt'];
      String date = (data['date'] ?? nested['date'] ?? '').toString();
      if (date.isEmpty && created is int && created > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(created).toLocal();
        date = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      }
      items.add({
        'id': doc.id,
        'title': title,
        'amount': amountRaw,
        'status': status,
        'date': date,
      });
    }
    items.sort((a, b) => (b['id'] ?? '').compareTo(a['id'] ?? ''));
    return items;
  }

  @override
  Future<Map<String, String>?> getJobForTask(String taskId) async {
    final uid = _uid;
    if (uid == null || taskId.trim().isEmpty) return null;
    final snap = await _db
        .collection('jobs')
        .where('taskId', isEqualTo: taskId.trim())
        .where('clientId', isEqualTo: uid)
        .limit(2)
        .get();
    if (snap.docs.isEmpty) return null;
    if (snap.docs.length > 1) return {'__error__': 'duplicate'};
    return _jobFromDoc(snap.docs.first);
  }

  @override
  Future<Map<String, dynamic>> updateJobTracking({
    required String jobId,
    required String stage,
    String note = '',
    int? etaMinutes,
  }) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('updateJobTracking');
      final res = await callable.call(<String, dynamic>{
        'jobId': jobId.trim(),
        'stage': stage.trim(),
        'note': note.trim(),
        'etaMinutes': ?etaMinutes,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {
        'ok': data['ok'] == true,
        'message': (data['message'] ?? 'Status updated.').toString(),
        'trackingStatus': (data['trackingStatus'] ?? stage).toString(),
      };
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not update tracking status.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Stream<Map<String, dynamic>?> watchJobForTask(String taskId) {
    final uid = _uid;
    final tid = taskId.trim();
    if (uid == null || tid.isEmpty) return const Stream.empty();
    return _db
        .collection('jobs')
        .where('taskId', isEqualTo: tid)
        .where('clientId', isEqualTo: uid)
        .limit(1)
        .snapshots()
        .map((snap) {
      if (snap.docs.isEmpty) return null;
      final doc = snap.docs.first;
      final data = doc.data();
      final historyRaw = data['trackingHistory'];
      final history = <Map<String, dynamic>>[];
      if (historyRaw is List) {
        for (final entry in historyRaw) {
          if (entry is Map) {
            history.add(Map<String, dynamic>.from(entry));
          }
        }
      }
      return <String, dynamic>{
        'jobId': (data['jobId'] ?? doc.id).toString(),
        'taskId': (data['taskId'] ?? tid).toString(),
        'taskTitle': (data['taskTitle'] ?? data['title'] ?? '').toString(),
        'workerId': (data['workerId'] ?? '').toString(),
        'workerName': (data['workerName'] ?? 'Worker').toString(),
        'amount': (data['amount'] ?? data['price'] ?? '').toString(),
        'status': (data['status'] ?? 'In Progress').toString(),
        'trackingStatus': (data['trackingStatus'] ?? '').toString(),
        'trackingNote': (data['trackingNote'] ?? '').toString(),
        'etaMinutes': data['etaMinutes'],
        'trackingUpdatedAt': data['trackingUpdatedAt'],
        'createdAt': data['createdAt'],
        'trackingHistory': history,
        'completionNote': (data['completionNote'] ?? '').toString(),
        'completionProofUrls': data['completionProofUrls'] is List
            ? (data['completionProofUrls'] as List).map((e) => e.toString()).toList()
            : const <String>[],
      };
    });
  }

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
      return _mapOffersSnapshot(snapshot, taskTitle);
    } catch (e, stack) {
      _report(e, stack);
      return [];
    }
  }

  List<Map<String, String>> _mapOffersSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    String taskIdOrTitle,
  ) {
    final needle = taskIdOrTitle.trim();
    final items = <Map<String, String>>[];
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final title = (data['taskTitle'] ?? '').toString();
      final tid = (data['taskId'] ?? '').toString();
      if (title != taskIdOrTitle && tid != needle) continue;
      items.add({
        'id': doc.id,
        'taskId': tid,
        'taskTitle': title,
        'taskOwnerId': (data['taskOwnerId'] ?? '').toString(),
        'workerId': (data['workerId'] ?? '').toString(),
        'workerName': (data['workerName'] ?? '').toString(),
        'price': (data['price'] ?? '').toString(),
        'message': (data['message'] ?? '').toString(),
        'status': (data['status'] ?? 'Pending').toString(),
        'updatedAt': (data['updatedAt'] ?? data['createdAt'] ?? '').toString(),
      });
    }
    items.sort((a, b) {
      final au = int.tryParse(a['updatedAt'] ?? '') ?? 0;
      final bu = int.tryParse(b['updatedAt'] ?? '') ?? 0;
      if (au != bu) return bu.compareTo(au);
      return (b['id'] ?? '').compareTo(a['id'] ?? '');
    });
    return items;
  }

  @override
  Stream<List<Map<String, String>>> watchOffersForTask(String taskIdOrTitle) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('offers')
        .where('taskOwnerId', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapOffersSnapshot(snap, taskIdOrTitle));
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
      final callable = FirebaseFunctions.instance.httpsCallable('acceptOffer');
      final res = await callable.call(<String, dynamic>{'offerId': offerId});
      final data = Map<String, dynamic>.from(res.data as Map);
      return {
        'ok': data['ok'] == true,
        'message': (data['message'] ?? 'Offer accepted.').toString(),
        'jobId': (data['jobId'] ?? '').toString(),
        'taskId': (data['taskId'] ?? '').toString(),
        'workerId': (data['workerId'] ?? '').toString(),
        'workerName': (data['workerName'] ?? '').toString(),
        'taskTitle': (data['taskTitle'] ?? '').toString(),
        'price': (data['price'] ?? '').toString(),
      };
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not accept offer.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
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

  String _savedJobDocId(String key) => Uri.encodeComponent('${_uid ?? ''}_$key');

  String _savedJobKeyForTask(Map<String, String> job) {
    final taskId = (job['taskId'] ?? job['docId'] ?? '').trim();
    if (taskId.isNotEmpty) return taskId;
    return (job['title'] ?? '').trim();
  }

  @override
  Future<void> saveJob(Map<String, String> job) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final key = _savedJobKeyForTask(job);
        if (key.isEmpty) return;
        final title = (job['title'] ?? '').trim();
        await _db.collection('savedJobs').doc(_savedJobDocId(key)).set({
          'ownerId': uid,
          'taskId': (job['taskId'] ?? job['docId'] ?? '').trim(),
          'title': title,
          'data': job,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      });

  @override
  Future<void> removeSavedJob(String keyOrTitle) => _run(() async {
        final uid = _uid;
        final needle = keyOrTitle.trim();
        if (uid == null || needle.isEmpty) return;
        await _db.collection('savedJobs').doc(_savedJobDocId(needle)).delete();
        // Clean up any legacy title-keyed saved doc for this user if present.
        final byTaskId = await _db
            .collection('savedJobs')
            .where('ownerId', isEqualTo: uid)
            .where('taskId', isEqualTo: needle)
            .get();
        if (byTaskId.docs.isNotEmpty) {
          final batch = _db.batch();
          for (final d in byTaskId.docs) {
            batch.delete(d.reference);
          }
          await batch.commit();
        }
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
      final docs = snapshot.docs.toList()
        ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
      final items = <Map<String, String>>[];
      for (final doc in docs) {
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
  Future<bool> isJobSaved(String keyOrTitle) async {
    final uid = _uid;
    final needle = keyOrTitle.trim();
    if (uid == null || needle.isEmpty) return false;
    try {
      final doc = await _db.collection('savedJobs').doc(_savedJobDocId(needle)).get();
      if (doc.exists) return true;
      final byTaskId = await _db
          .collection('savedJobs')
          .where('ownerId', isEqualTo: uid)
          .where('taskId', isEqualTo: needle)
          .limit(1)
          .get();
      return byTaskId.docs.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String _scopedDocId(String key) => Uri.encodeComponent('${_uid ?? ''}_$key');

  String _workerKey(Map<String, String> worker) {
    final id = (worker['id'] ?? worker['workerId'] ?? worker['uid'] ?? '').trim();
    if (id.isNotEmpty) return id;
    return (worker['name'] ?? '').trim().toLowerCase();
  }

  @override
  Future<void> saveWorker(Map<String, String> worker) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final key = _workerKey(worker);
        if (key.isEmpty) return;
        await _db.collection('savedWorkers').doc(_scopedDocId(key)).set({
          'ownerId': uid,
          'workerId': key,
          'name': (worker['name'] ?? '').trim(),
          'data': worker,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      });

  @override
  Future<void> removeSavedWorker(String workerKey) => _run(() async {
        final uid = _uid;
        final needle = workerKey.trim();
        if (uid == null || needle.isEmpty) return;
        await _db.collection('savedWorkers').doc(_scopedDocId(needle)).delete();
      });

  @override
  Future<List<Map<String, String>>> getSavedWorkers() async {
    final uid = _uid;
    if (uid == null) return [];
    try {
      final snapshot = await _db
          .collection('savedWorkers')
          .where('ownerId', isEqualTo: uid)
          .get();
      final docs = snapshot.docs.toList()
        ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
      final items = <Map<String, String>>[];
      for (final doc in docs) {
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
  Future<bool> isWorkerSaved(String workerKey) async {
    final uid = _uid;
    final needle = workerKey.trim();
    if (uid == null || needle.isEmpty) return false;
    try {
      final doc = await _db.collection('savedWorkers').doc(_scopedDocId(needle)).get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> blockWorker(Map<String, String> worker) => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final key = _workerKey(worker);
        if (key.isEmpty) return;
        await _db.collection('blockedUsers').doc(_scopedDocId(key)).set({
          'ownerId': uid,
          'blockedId': key,
          'name': (worker['name'] ?? '').trim(),
          'data': worker,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      });

  @override
  Future<void> unblockWorker(String workerKey) => _run(() async {
        final uid = _uid;
        final needle = workerKey.trim();
        if (uid == null || needle.isEmpty) return;
        await _db.collection('blockedUsers').doc(_scopedDocId(needle)).delete();
      });

  @override
  Future<List<Map<String, String>>> getBlockedWorkers() async {
    final uid = _uid;
    if (uid == null) return [];
    try {
      final snapshot = await _db
          .collection('blockedUsers')
          .where('ownerId', isEqualTo: uid)
          .get();
      final docs = snapshot.docs.toList()
        ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
      final items = <Map<String, String>>[];
      for (final doc in docs) {
        final data = stringMap(doc.data()['data']);
        if (data.isNotEmpty) {
          items.add(data);
        } else {
          final id = (doc.data()['blockedId'] ?? '').toString();
          if (id.isNotEmpty) {
            items.add({
              'id': id,
              'name': (doc.data()['name'] ?? 'Blocked user').toString(),
            });
          }
        }
      }
      return items;
    } catch (e, stack) {
      _report(e, stack);
      return [];
    }
  }

  @override
  Future<bool> isWorkerBlocked(String workerKey) async {
    final uid = _uid;
    final needle = workerKey.trim();
    if (uid == null || needle.isEmpty) return false;
    try {
      final doc = await _db.collection('blockedUsers').doc(_scopedDocId(needle)).get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _hasJobRelationship(String otherUserId) async {
    final uid = _uid;
    if (uid == null || otherUserId.trim().isEmpty) return false;
    // Allow chat only when a real job/task assignment exists between the two users.
    final asClient = await _db
        .collection('jobs')
        .where('clientId', isEqualTo: uid)
        .where('workerId', isEqualTo: otherUserId)
        .limit(1)
        .get();
    if (asClient.docs.isNotEmpty) return true;
    final asWorker = await _db
        .collection('jobs')
        .where('workerId', isEqualTo: uid)
        .where('clientId', isEqualTo: otherUserId)
        .limit(1)
        .get();
    return asWorker.docs.isNotEmpty;
  }

  @override
  Future<String?> resolveChatIdForParticipant(String otherUserId) async {
    final uid = _uid;
    final other = otherUserId.trim();
    if (uid == null || other.isEmpty || other == uid) return null;
    final chatId = deterministicChatIdForParticipants([uid, other]);
    final chatRef = _db.collection('chats').doc(chatId);
    final existing = await chatRef.get();
    if (existing.exists) {
      final data = existing.data();
      final participants = (data?['participants'] is List)
          ? (data!['participants'] as List).map((e) => e.toString()).toList()
          : <String>[];
      if (participants.contains(uid) && participants.contains(other)) return chatId;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'You do not have access to this conversation.',
      );
    }
    // Do not create/open a new conversation without a verified task/job relationship.
    final allowed = await _hasJobRelationship(other);
    if (!allowed) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Chat is available only for users with an assigned job relationship.',
      );
    }
    return chatId;
  }

  @override
  Stream<List<Map<String, dynamic>>> watchChatMessages(String chatId, {int limit = 100}) {
    final uid = _uid;
    if (uid == null || chatId.isEmpty) return const Stream.empty();
    return _db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .limitToLast(limit)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              final inner = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : <String, dynamic>{};
              return <String, dynamic>{
                'id': d.id,
                'text': (data['text'] ?? inner['text'] ?? '').toString(),
                'imageUrl': (data['imageUrl'] ?? inner['imageUrl'] ?? '').toString(),
                'senderId': (data['senderId'] ?? '').toString(),
                'createdAt': data['createdAt'],
                'type': (data['type'] ?? inner['type'] ?? 'text').toString(),
                'from': (data['senderId'] ?? '') == uid ? 'me' : 'them',
              };
            }).toList());
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMyConversations({int limit = 50}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    // Avoid composite-index dependency; sort client-side.
    return _db
        .collection('chats')
        .where('participants', arrayContains: uid)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final items = snap.docs.map((d) {
        final data = d.data();
        final participants = (data['participants'] is List)
            ? (data['participants'] as List).map((e) => e.toString()).toList()
            : <String>[];
        final other = participants.firstWhere((e) => e != uid, orElse: () => '');
        final unreadBy = (data['unreadBy'] is Map) ? Map<String, dynamic>.from(data['unreadBy']) : <String, dynamic>{};
        return <String, dynamic>{
          'id': d.id,
          'participants': participants,
          'otherUserId': other,
          'lastMessage': (data['lastMessage'] ?? '').toString(),
          'lastSenderId': (data['lastSenderId'] ?? '').toString(),
          'updatedAt': data['updatedAt'],
          'unreadCount': (unreadBy[uid] is num) ? (unreadBy[uid] as num).toInt() : 0,
        };
      }).toList();
      items.sort((a, b) {
        final av = a['updatedAt'];
        final bv = b['updatedAt'];
        final ai = av is num ? av.toInt() : 0;
        final bi = bv is num ? bv.toInt() : 0;
        return bi.compareTo(ai);
      });
      return items;
    });
  }

  @override
  Stream<Map<String, dynamic>> watchChatMeta(String chatId) {
    final uid = _uid;
    if (uid == null || chatId.isEmpty) return const Stream.empty();
    return _db.collection('chats').doc(chatId).snapshots().map((snap) {
      if (!snap.exists) return const <String, dynamic>{};
      final data = snap.data() ?? const <String, dynamic>{};
      return <String, dynamic>{
        'participants': (data['participants'] is List)
            ? (data['participants'] as List).map((e) => e.toString()).toList()
            : <String>[],
        'unreadBy': (data['unreadBy'] is Map) ? Map<String, dynamic>.from(data['unreadBy']) : <String, dynamic>{},
        'lastReadBy': (data['lastReadBy'] is Map) ? Map<String, dynamic>.from(data['lastReadBy']) : <String, dynamic>{},
        'typingBy': (data['typingBy'] is Map) ? Map<String, dynamic>.from(data['typingBy']) : <String, dynamic>{},
      };
    });
  }

  @override
  Future<void> setChatTyping(String chatId, bool isTyping) async {
    final uid = _uid;
    if (uid == null || chatId.isEmpty) return;
    try {
      final ref = _db.collection('chats').doc(chatId);
      final snap = await ref.get();
      if (!snap.exists) return;
      await ref.update({
        'typingBy.$uid': isTyping ? DateTime.now().millisecondsSinceEpoch : null,
      });
    } catch (_) {
      // Typing indicator is best-effort and must never break messaging.
    }
  }

  @override
  Future<String?> uploadChatImage({
    required String chatId,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    final uid = _uid;
    if (uid == null || chatId.isEmpty || bytes.isEmpty) return null;
    if (bytes.length > 10 * 1024 * 1024) {
      throw FirebaseException(
        plugin: 'firebase_storage',
        code: 'invalid-argument',
        message: 'Image must be smaller than 10 MB.',
      );
    }
    final safeExt = fileExtension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
    final name = '${DateTime.now().millisecondsSinceEpoch}_$uid.${safeExt.isEmpty ? 'jpg' : safeExt}';
    final ref = FirebaseStorage.instance.ref().child('chat_images/$chatId/$name');
    final task = await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return task.ref.getDownloadURL();
  }

  @override
  Future<void> addChatImageMessage({
    required String chatKey,
    required String imageUrl,
    required List<String> participantIds,
    String caption = '',
  }) =>
      _run(() async {
        final uid = _uid;
        if (uid == null) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'unauthenticated', message: 'You must be signed in.');
        }
        final trimmedUrl = imageUrl.trim();
        if (!trimmedUrl.startsWith('https://')) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'invalid-argument', message: 'Invalid image URL.');
        }
        final participants = <String>{
          uid,
          ...participantIds.where((e) => e.trim().isNotEmpty),
        }.map((e) => e.trim()).toSet().toList()..sort();
        if (participants.length != 2 || !participants.contains(uid)) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'failed-precondition',
            message: 'A valid other participant is required to send an image.',
          );
        }
        final other = participants.firstWhere((p) => p != uid, orElse: () => '');
        final chat = _db.collection('chats').doc(deterministicChatIdForParticipants(participants));
        final chatSnap = await chat.get();
        if (!chatSnap.exists) {
          final allowed = await _hasJobRelationship(other);
          if (!allowed) {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
              message: 'Chat is available only for users with an assigned job relationship.',
            );
          }
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        final trimmedCaption = caption.trim();
        final preview = trimmedCaption.isNotEmpty ? trimmedCaption : 'Photo';
        final batch = _db.batch();
        batch.set(
          chat,
          {
            'updatedAt': now,
            'lastMessageAt': now,
            'lastMessage': preview,
            'lastSenderId': uid,
            'participants': participants,
            'participantIds': participants,
            'chatType': 'direct',
            'unreadBy': {
              uid: 0,
              other: FieldValue.increment(1),
            },
            'lastReadBy': {
              uid: now,
            },
            'typingBy': {
              uid: null,
            },
          },
          SetOptions(merge: true),
        );
        batch.set(chat.collection('messages').doc(), {
          'senderId': uid,
          'createdAt': now,
          'type': 'image',
          'imageUrl': trimmedUrl,
          if (trimmedCaption.isNotEmpty) 'text': trimmedCaption,
          'data': {
            'type': 'image',
            'imageUrl': trimmedUrl,
            if (trimmedCaption.isNotEmpty) 'text': trimmedCaption,
          },
        });
        await batch.commit();
      });

  @override
  Future<void> markChatRead(String chatId) => _run(() async {
        final uid = _uid;
        if (uid == null || chatId.isEmpty) return;
        final ref = _db.collection('chats').doc(chatId);
        final snap = await ref.get();
        if (!snap.exists) return;
        final data = snap.data();
        final participants = (data?['participants'] is List)
            ? (data!['participants'] as List).map((e) => e.toString()).toList()
            : <String>[];
        if (!participants.contains(uid)) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'You do not have access to this conversation.');
        }
        final unreadBy = (data?['unreadBy'] is Map) ? Map<String, dynamic>.from(data!['unreadBy']) : <String, dynamic>{};
        final current = (unreadBy[uid] is num) ? (unreadBy[uid] as num).toInt() : 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        final update = <String, Object?>{
          'lastReadBy.$uid': now,
        };
        if (current > 0) {
          update['unreadBy.$uid'] = 0;
        }
        await ref.update(update);
      });

  @override
  Stream<List<Map<String, dynamic>>> watchMyNotifications({int limit = 100}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('notifications')
        .doc(uid)
        .collection('items')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              final inner = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : <String, dynamic>{};
              return <String, dynamic>{
                'id': d.id,
                'type': (data['type'] ?? inner['type'] ?? '').toString(),
                'title': (data['title'] ?? inner['title'] ?? '').toString(),
                'body': (data['body'] ?? inner['body'] ?? '').toString(),
                'read': data['read'] == true,
                'createdAt': data['createdAt'],
                'senderId': (data['senderId'] ?? inner['senderId'] ?? '').toString(),
                'eventType': (data['eventType'] ?? '').toString(),
                'raw': data,
                'data': inner,
              };
            }).toList());
  }

  @override
  Future<void> markNotificationRead(String notificationId) => _run(() async {
        final uid = _uid;
        if (uid == null || notificationId.isEmpty) return;
        await _db.collection('notifications').doc(uid).collection('items').doc(notificationId).set({
          'read': true,
          'readAt': DateTime.now().millisecondsSinceEpoch,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      });

  @override
  Future<void> markAllNotificationsRead() => _run(() async {
        final uid = _uid;
        if (uid == null) return;
        final snap = await _db
            .collection('notifications')
            .doc(uid)
            .collection('items')
            .where('read', isEqualTo: false)
            .limit(200)
            .get();
        if (snap.docs.isEmpty) return;
        final batch = _db.batch();
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final d in snap.docs) {
          batch.set(d.reference, {'read': true, 'readAt': now, 'updatedAt': now}, SetOptions(merge: true));
        }
        await batch.commit();
      });

  @override
  Stream<List<Map<String, dynamic>>> watchMyPayments({int limit = 100}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('payments')
        .where('clientId', isEqualTo: uid)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final items = snap.docs.map((d) {
        final data = d.data();
        return <String, dynamic>{
          'paymentId': (data['paymentId'] ?? d.id).toString(),
          'receiptNumber': (data['receiptNumber'] ?? '').toString(),
          'jobId': (data['jobId'] ?? '').toString(),
          'taskId': (data['taskId'] ?? '').toString(),
          'taskTitle': (data['taskTitle'] ?? 'Task').toString(),
          'workerId': (data['workerId'] ?? '').toString(),
          'workerName': (data['workerName'] ?? 'Worker').toString(),
          'amount': (data['amount'] ?? '0').toString(),
          'amountValue': (data['amountValue'] is num) ? (data['amountValue'] as num).toDouble() : 0.0,
          'currency': (data['currency'] ?? 'PKR').toString(),
          'method': (data['method'] ?? '').toString(),
          'status': (data['status'] ?? 'Pending Verification').toString(),
          'refundStatus': (data['refundStatus'] ?? 'none').toString(),
          'gatewayRef': (data['gatewayRef'] ?? '').toString(),
          'verified': data['verified'] == true,
          'createdAt': data['createdAt'],
          'updatedAt': data['updatedAt'],
        };
      }).toList();
      items.sort((a, b) {
        final ai = a['createdAt'] is num ? (a['createdAt'] as num).toInt() : 0;
        final bi = b['createdAt'] is num ? (b['createdAt'] as num).toInt() : 0;
        return bi.compareTo(ai);
      });
      return items;
    });
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMyRefundRequests({int limit = 100}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('refundRequests')
        .where('clientId', isEqualTo: uid)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final items = snap.docs.map((d) {
        final data = d.data();
        return <String, dynamic>{
          'refundId': (data['refundId'] ?? d.id).toString(),
          'paymentId': (data['paymentId'] ?? '').toString(),
          'receiptNumber': (data['receiptNumber'] ?? '').toString(),
          'jobId': (data['jobId'] ?? '').toString(),
          'taskTitle': (data['taskTitle'] ?? 'Task').toString(),
          'amount': (data['amount'] ?? '0').toString(),
          'currency': (data['currency'] ?? 'PKR').toString(),
          'reason': (data['reason'] ?? '').toString(),
          'details': (data['details'] ?? '').toString(),
          'status': (data['status'] ?? 'open').toString(),
          'resolution': (data['resolution'] ?? '').toString(),
          'createdAt': data['createdAt'],
          'updatedAt': data['updatedAt'],
        };
      }).toList();
      items.sort((a, b) {
        final ai = a['createdAt'] is num ? (a['createdAt'] as num).toInt() : 0;
        final bi = b['createdAt'] is num ? (b['createdAt'] as num).toInt() : 0;
        return bi.compareTo(ai);
      });
      return items;
    });
  }

  @override
  Future<Map<String, dynamic>> initiatePayment({
    required String jobId,
    required String method,
  }) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('initiatePayment');
      final res = await callable.call(<String, dynamic>{
        'jobId': jobId.trim(),
        'method': method.trim().toLowerCase(),
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {
        'ok': data['ok'] == true,
        'paymentId': (data['paymentId'] ?? '').toString(),
        'receiptNumber': (data['receiptNumber'] ?? '').toString(),
        'status': (data['status'] ?? '').toString(),
        'amount': (data['amount'] ?? '').toString(),
        'message': (data['message'] ?? 'Payment record created.').toString(),
      };
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not initiate payment.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Future<Map<String, dynamic>> requestRefund({
    required String paymentId,
    required String reason,
    String details = '',
  }) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('requestRefund');
      final res = await callable.call(<String, dynamic>{
        'paymentId': paymentId.trim(),
        'reason': reason.trim(),
        'details': details.trim(),
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {
        'ok': data['ok'] == true,
        'refundId': (data['refundId'] ?? '').toString(),
        'status': (data['status'] ?? 'open').toString(),
        'message': (data['message'] ?? 'Refund request submitted.').toString(),
      };
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not submit refund request.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> watchMyWithdrawals({int limit = 100}) {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('withdrawals')
        .where('workerId', isEqualTo: uid)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final items = snap.docs.map((d) {
        final data = d.data();
        return <String, dynamic>{
          'withdrawalId': (data['withdrawalId'] ?? d.id).toString(),
          'workerId': (data['workerId'] ?? uid).toString(),
          'amount': (data['amount'] ?? '0').toString(),
          'amountValue': data['amountValue'] is num ? (data['amountValue'] as num).toDouble() : 0.0,
          'currency': (data['currency'] ?? 'PKR').toString(),
          'method': (data['method'] ?? '').toString(),
          'accountTitle': (data['accountTitle'] ?? '').toString(),
          'accountNumber': (data['accountNumber'] ?? '').toString(),
          'status': (data['status'] ?? 'pending').toString(),
          'payoutStatus': (data['payoutStatus'] ?? data['status'] ?? 'pending').toString(),
          'payoutRef': (data['payoutRef'] ?? '').toString(),
          'resolution': (data['resolution'] ?? '').toString(),
          'createdAt': data['createdAt'],
          'updatedAt': data['updatedAt'],
        };
      }).toList();
      items.sort((a, b) {
        final ai = a['createdAt'] is num ? (a['createdAt'] as num).toInt() : 0;
        final bi = b['createdAt'] is num ? (b['createdAt'] as num).toInt() : 0;
        return bi.compareTo(ai);
      });
      return items;
    });
  }

  @override
  Future<Map<String, dynamic>> requestWithdrawal({
    required String amount,
    required String method,
    required String accountTitle,
    required String accountNumber,
  }) async {
    if (_uid == null) return {'ok': false, 'message': 'You must be signed in.'};
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('requestWithdrawal');
      final res = await callable.call(<String, dynamic>{
        'amount': amount.trim(),
        'method': method.trim().toLowerCase(),
        'accountTitle': accountTitle.trim(),
        'accountNumber': accountNumber.trim(),
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      return {
        'ok': data['ok'] == true,
        'withdrawalId': (data['withdrawalId'] ?? '').toString(),
        'status': (data['status'] ?? 'pending').toString(),
        'amount': (data['amount'] ?? amount).toString(),
        'availableBalance': data['availableBalance'],
        'message': (data['message'] ?? 'Withdrawal request submitted.').toString(),
      };
    } on FirebaseFunctionsException catch (e) {
      return {'ok': false, 'message': e.message ?? 'Could not submit withdrawal request.'};
    } catch (e, stack) {
      _report(e, stack);
      return {'ok': false, 'message': firestoreMessage(e)};
    }
  }
}
