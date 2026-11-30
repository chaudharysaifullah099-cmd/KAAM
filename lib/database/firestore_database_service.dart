import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../auth/session.dart';
import '../client_screens/sample_data.dart';
import '../state/app_state.dart';
import '../worker_screens/worker_sample_data.dart';
import 'database_service.dart';

class FirestoreDatabaseService implements DatabaseService {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  bool _ready = false;
  String? _listenerUid;

  String? get _uid => _listenerUid ?? FirebaseAuth.instance.currentUser?.uid;

  @override
  Future<void> initialize() async {
    _ready = true;
    await _seedSamples();
    await loadSharedData();
    FirebaseAuth.instance.authStateChanges().listen((user) {
      _listenerUid = user?.uid;
      _run(() async {
        if (user != null) await _seedSamples();
        await loadSharedData();
        await syncCurrentUser();
      });
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_ready) return;
    try {
      await action();
    } catch (e) {
      debugPrint('Firestore operation failed: $e');
    }
  }

  Future<void> _seedSamples() => _run(() async {
        await _seedWorkers();
        await _seedTasks();
        await _seedJobs();
        await _seedEarnings();
      });

  Future<void> _seedIfEmpty(String name, Future<void> Function() write) async {
    final snapshot = await _db.collection(name).limit(1).get();
    if (snapshot.docs.isNotEmpty) return;
    await write();
  }

  Future<void> _seedWorkers() => _seedIfEmpty('workers', () async {
        final batch = _db.batch();
        for (var i = 0; i < sampleWorkers.length; i++) {
          batch.set(_db.collection('workers').doc('sample_$i'), {
            'data': sampleWorkers[i],
            'createdAt': i,
          });
        }
        await batch.commit();
      });

  Future<void> _seedTasks() => _seedIfEmpty('tasks', () async {
        final batch = _db.batch();
        for (var i = 0; i < sampleTasks.length; i++) {
          batch.set(_db.collection('tasks').doc('client_sample_$i'), {
            'kind': 'client',
            'ownerId': 'sample',
            'data': sampleTasks[i],
            'title': sampleTasks[i]['title'] ?? '',
            'status': sampleTasks[i]['status'] ?? 'Open',
            'createdAt': i,
          });
        }
        for (var i = 0; i < sampleOpenTasks.length; i++) {
          batch.set(_db.collection('tasks').doc('open_sample_$i'), {
            'kind': 'open',
            'ownerId': 'sample',
            'data': sampleOpenTasks[i],
            'title': sampleOpenTasks[i]['title'] ?? '',
            'status': 'Open',
            'createdAt': i,
          });
        }
        await batch.commit();
      });

  Future<void> _seedJobs() => _seedIfEmpty('jobs', () async {
        final batch = _db.batch();
        for (var i = 0; i < sampleJobs.length; i++) {
          batch.set(_db.collection('jobs').doc('sample_$i'), {
            'ownerId': 'sample',
            'data': sampleJobs[i],
            'title': sampleJobs[i]['title'] ?? '',
            'createdAt': i,
          });
        }
        await batch.commit();
      });

  Future<void> _seedEarnings() => _seedIfEmpty('earnings', () async {
        final batch = _db.batch();
        for (var i = 0; i < earnings.length; i++) {
          batch.set(_db.collection('earnings').doc('sample_$i'), {
            'ownerId': 'sample',
            'data': earnings[i],
            'createdAt': i,
          });
        }
        await batch.commit();
      });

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

  Future<void> loadSharedData() => _run(() async {
        final snapshot = await _db.collection('tasks').get();
        final docs = snapshot.docs.toList()
          ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));

        final client = <Map<String, String>>[];
        final open = <Map<String, String>>[];
        final jobs = <Map<String, String>>[];
        final applied = <String>{};

        for (final doc in docs) {
          final data = doc.data();
          final item = stringMap(data['data']);
          if (item.isEmpty) continue;
          final owner = data['ownerId'] as String?;
          final visible = owner == null || owner == 'sample' || owner == _uid;
          if (data['kind'] == 'open') {
            open.add(item);
          } else if (visible) {
            client.add(item);
          }
        }

        final jobSnapshot = await _db.collection('jobs').get();
        final jobDocs = jobSnapshot.docs.toList()
          ..sort((a, b) => createdAt(b).compareTo(createdAt(a)));
        for (final doc in jobDocs) {
          final data = doc.data();
          final owner = data['ownerId'] as String?;
          if (owner != null && owner != 'sample' && owner != _uid) continue;
          final item = stringMap(data['data']);
          if (item.isEmpty) continue;
          jobs.add(item);
          final title = item['title'];
          if (title != null) applied.add(title);
        }

        final workerSnapshot = await _db.collection('workers').get();
        final workers = <Map<String, String>>[];
        for (final doc in workerSnapshot.docs) {
          final item = stringMap(doc.data()['data']);
          if (item.isNotEmpty) workers.add(item);
        }

        final reviewSnapshot = await _db.collection('reviews').get();
        final reviews = <Map<String, String>>[];
        for (final doc in reviewSnapshot.docs) {
          final item = stringMap(doc.data()['data']);
          if (item.isNotEmpty) reviews.add(item);
        }

        final chatSnapshot = await _db.collection('chats').get();
        for (final doc in chatSnapshot.docs) {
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
        }

        if (client.isNotEmpty) {
          myTasks
            ..clear()
            ..addAll(client);
        }
        if (open.isNotEmpty) {
          openTasks
            ..clear()
            ..addAll(open);
        }
        if (jobs.isNotEmpty) {
          myJobs
            ..clear()
            ..addAll(jobs);
        }
        if (workers.isNotEmpty) {
          workerList
            ..clear()
            ..addAll(workers);
        }
        if (reviews.isNotEmpty) {
          appState.reviews
            ..clear()
            ..addAll(reviews);
        }
        appliedTasks
          ..clear()
          ..addAll(applied);
        appState.markChanged();
      });

  @override
  Future<void> syncCurrentUser() => _run(() async {
        if (_uid == null) return;

        final snapshot = await _db.collection('users').doc(_uid).get();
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
          if (role != null && role.isNotEmpty) {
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
            .doc(_uid)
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
  void saveProfile() => _run(() async {
        if (_uid == null) return;
        final user = <String, Object?>{
          'email': UserSession.email,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        };
        if (UserSession.name.isNotEmpty) user['name'] = UserSession.name;
        if (UserSession.role.isNotEmpty) user['role'] = UserSession.role;
        if (UserSession.city.isNotEmpty) user['city'] = UserSession.city;
        if (UserSession.bio.isNotEmpty) user['bio'] = UserSession.bio;
        if (UserSession.skills.isNotEmpty) {
          user['skills'] = UserSession.skills.toList();
        }
        user['workPreference'] = UserSession.workPreference;
        final existing = await _db.collection('users').doc(_uid).get();
        if (!existing.exists) {
          user['verificationStatus'] = appState.verificationStatus;
          user['language'] = appState.language;
          user['toggles'] = Map<String, bool>.from(appState.toggles);
        }
        await _db.collection('users').doc(_uid).set(user, SetOptions(merge: true));

        if (UserSession.isWorker && UserSession.name.isNotEmpty) {
          final initials = UserSession.initials;
          await _db.collection('workers').doc(_uid).set({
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
          await loadSharedData();
        }
      });

  @override
  void saveSettings() => _run(() async {
        if (_uid == null) return;
        await _db.collection('users').doc(_uid).set({
          'language': appState.language,
          'toggles': Map<String, bool>.from(appState.toggles),
        }, SetOptions(merge: true));
      });

  @override
  void saveVerificationStatus(String status) => _run(() async {
        if (_uid == null) return;
        await _db.collection('users').doc(_uid).set({
          'verificationStatus': status,
        }, SetOptions(merge: true));
      });

  @override
  void addTask(Map<String, String> task) => _run(() async {
        final batch = _db.batch();
        batch.set(_db.collection('tasks').doc(), {
          'kind': 'client',
          'ownerId': _uid ?? 'sample',
          'data': task,
          'title': task['title'] ?? '',
          'status': task['status'] ?? 'Open',
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
        batch.set(_db.collection('tasks').doc(), {
          'kind': 'open',
          'ownerId': _uid ?? 'sample',
          'data': {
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
            'posted': 'Just now',
            'description': task['description'] ?? '',
          },
          'title': task['title'] ?? '',
          'status': 'Open',
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
        await batch.commit();
      });

  @override
  void updateTask(String title, Map<String, String> changes) => _run(() async {
        final snapshot =
            await _db.collection('tasks').where('title', isEqualTo: title).get();
        final batch = _db.batch();
        for (final doc in snapshot.docs) {
          if (doc.data()['kind'] != 'client') continue;
          final update = <String, Object?>{};
          for (final entry in changes.entries) {
            update['data.${entry.key}'] = entry.value;
          }
          if (changes.containsKey('status')) {
            update['status'] = changes['status'];
          }
          batch.update(doc.reference, update);
        }
        await batch.commit();
      });

  Future<DocumentReference<Map<String, dynamic>>?> _jobFor(
    String title,
  ) async {
    final snapshot = await _db
        .collection('jobs')
        .where('title', isEqualTo: title)
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) return null;
    return snapshot.docs.first.reference;
  }

  @override
  void addJob(Map<String, String> job) => _run(() async {
        await _db.collection('jobs').add({
          'ownerId': _uid ?? 'sample',
          'data': job,
          'title': job['title'] ?? '',
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  void updateJob(String title, Map<String, String> changes) => _run(() async {
        final reference = await _jobFor(title);
        if (reference == null) return;
        final update = <String, Object?>{};
        for (final entry in changes.entries) {
          update['data.${entry.key}'] = entry.value;
        }
        await reference.update(update);
      });

  @override
  void deleteJob(String title) => _run(() async {
        final reference = await _jobFor(title);
        if (reference == null) return;
        await reference.delete();
      });

  @override
  void addEarning(Map<String, String> earning) => _run(() async {
        await _db.collection('earnings').add({
          'ownerId': _uid ?? 'sample',
          'data': earning,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  void addReview(Map<String, String> review) => _run(() async {
        await _db.collection('reviews').add({
          'data': review,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  void addChatMessage(String key, Map<String, String> message) => _run(() async {
        final chat = _db.collection('chats').doc(Uri.encodeComponent(key));
        await chat.set({'updatedAt': DateTime.now().millisecondsSinceEpoch},
            SetOptions(merge: true));
        await chat.collection('messages').add({
          'data': message,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });

  @override
  void addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) =>
      _run(() async {
        if (_uid == null) return;
        final data = <String, String>{
          'type': type,
          'title': title,
          'time': 'Just now',
          ...extra,
        };
        await _db
            .collection('notifications')
            .doc(_uid)
            .collection('items')
            .add({
          'data': data,
          'audience': client ? 'client' : 'worker',
          'createdAt': DateTime.now().millisecondsSinceEpoch,
        });
      });
}
