import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/widgets.dart';

class CollectionInitStatus {
  CollectionInitStatus({
    required this.path,
    required this.type,
    required this.purpose,
    required this.status,
    required this.detail,
    this.canInitialize = false,
  });

  final String path;
  final String type; // collection / subcollection
  final String purpose;
  final String status; // Initialized / Awaiting real application data / Not initialized / Unknown
  final String detail;
  final bool canInitialize;
}

class FirebaseCollectionInitScreen extends StatefulWidget {
  const FirebaseCollectionInitScreen({super.key});

  @override
  State<FirebaseCollectionInitScreen> createState() => _FirebaseCollectionInitScreenState();
}

class _FirebaseCollectionInitScreenState extends State<FirebaseCollectionInitScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<CollectionInitStatus> _items = [];

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _checkAll();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<bool> _docExists(String collection, String docId) async {
    final snap = await _db.collection(collection).doc(docId).get();
    return snap.exists;
  }

  Future<bool> _collectionHasAnyDoc(String collection) async {
    final snap = await _db.collection(collection).limit(1).get();
    return snap.docs.isNotEmpty;
  }

  Future<bool> _subcollectionHasAnyDoc(String collection, String docId, String sub) async {
    final snap = await _db.collection(collection).doc(docId).collection(sub).limit(1).get();
    return snap.docs.isNotEmpty;
  }

  Future<List<CollectionInitStatus>> _checkAll() async {
    final uid = _uid;
    final signedIn = uid != null;

    Future<CollectionInitStatus> topLevel(String name, String purpose, {
      bool requiresOwner = false,
      bool realDomainData = true,
    }) async {
      if (!signedIn) {
        return CollectionInitStatus(
          path: name,
          type: 'Collection',
          purpose: purpose,
          status: 'Unknown (sign in required)',
          detail: 'Sign in with a real Firebase account to check this path.',
        );
      }
      if (requiresOwner) {
        // Owner-specific collections cannot be safely listed globally.
        return CollectionInitStatus(
          path: name,
          type: 'Collection',
          purpose: purpose,
          status: 'Awaiting real application data',
          detail: realDomainData
              ? 'This collection is created when real app data is written by an authenticated owner. No fake records will be created.'
              : 'Requires owner context.',
        );
      }
      try {
        final exists = await _collectionHasAnyDoc(name);
        return CollectionInitStatus(
          path: name,
          type: 'Collection',
          purpose: purpose,
          status: exists ? 'Initialized (has documents)' : 'Awaiting real application data',
          detail: exists
              ? 'At least one document exists. (Not created by this tool.)'
              : 'No documents found. This collection will appear when real application data is created. No fake records will be created.',
        );
      } catch (e) {
        return CollectionInitStatus(
          path: name,
          type: 'Collection',
          purpose: purpose,
          status: 'Unknown (permission/config)',
          detail: 'Could not check: $e',
        );
      }
    }

    final items = <CollectionInitStatus>[];

    // users/{uid}
    if (!signedIn) {
      items.add(CollectionInitStatus(path: 'users/{uid}', type: 'Collection', purpose: 'Private user profile/settings/role/FCM token.', status: 'Unknown (sign in required)', detail: 'Sign in to check/create your own user document.'));
    } else {
      try {
        final exists = await _docExists('users', uid);
        items.add(CollectionInitStatus(
          path: 'users/{uid}',
          type: 'Collection',
          purpose: 'Private user profile/settings/role/FCM token.',
          status: exists ? 'Initialized' : 'Not initialized',
          detail: exists ? 'User document exists for the signed-in user.' : 'User document missing. Can create a safe owner profile container document.',
          canInitialize: !exists,
        ));
      } catch (e) {
        items.add(CollectionInitStatus(path: 'users/{uid}', type: 'Collection', purpose: 'Private user profile/settings/role/FCM token.', status: 'Unknown (permission/config)', detail: '$e'));
      }
    }

    items.add(await topLevel('tasks', 'Client tasks and open task board records.'));
    items.add(await topLevel('jobs', 'Worker job/application records.'));
    items.add(await topLevel('workers', 'Worker directory/profile documents.'));
    items.add(await topLevel('reviews', 'Reviews and ratings.'));

    // chats
    items.add(await topLevel('chats', 'Chat conversation containers.'));

    // chats/{chatId}/messages
    items.add(CollectionInitStatus(
      path: 'chats/{chatId}/messages',
      type: 'Subcollection',
      purpose: 'Messages inside a chat conversation.',
      status: 'Awaiting real application data',
      detail: 'Subcollection is created when a real chat message is sent. No fake messages will be created.',
    ));

    // notifications/{uid}
    if (!signedIn) {
      items.add(CollectionInitStatus(path: 'notifications/{uid}', type: 'Collection (container doc)', purpose: 'Per-user notifications container.', status: 'Unknown (sign in required)', detail: 'Sign in to check/create your own notifications container.'));
    } else {
      try {
        final exists = await _docExists('notifications', uid);
        items.add(CollectionInitStatus(
          path: 'notifications/{uid}',
          type: 'Collection (container doc)',
          purpose: 'Per-user notifications container.',
          status: exists ? 'Initialized' : 'Not initialized',
          detail: exists ? 'Notifications container document exists for the signed-in user.' : 'Can create a safe empty container document (no fake notification items).',
          canInitialize: !exists,
        ));
      } catch (e) {
        items.add(CollectionInitStatus(path: 'notifications/{uid}', type: 'Collection (container doc)', purpose: 'Per-user notifications container.', status: 'Unknown (permission/config)', detail: '$e'));
      }
    }

    // notifications/{uid}/items
    if (!signedIn) {
      items.add(CollectionInitStatus(path: 'notifications/{uid}/items', type: 'Subcollection', purpose: 'Per-user notification items.', status: 'Unknown (sign in required)', detail: 'Sign in to check this path.'));
    } else {
      try {
        final exists = await _subcollectionHasAnyDoc('notifications', uid, 'items');
        items.add(CollectionInitStatus(
          path: 'notifications/{uid}/items',
          type: 'Subcollection',
          purpose: 'Per-user notification items.',
          status: exists ? 'Initialized (has documents)' : 'Awaiting real application data',
          detail: exists ? 'At least one notification item exists.' : 'Created when a real notification event occurs. No fake notifications will be created.',
        ));
      } catch (e) {
        items.add(CollectionInitStatus(path: 'notifications/{uid}/items', type: 'Subcollection', purpose: 'Per-user notification items.', status: 'Unknown (permission/config)', detail: '$e'));
      }
    }

    items.add(CollectionInitStatus(
      path: 'earnings',
      type: 'Collection',
      purpose: 'Worker earnings/payment summary records.',
      status: signedIn ? 'Awaiting real application data' : 'Unknown (sign in required)',
      detail: 'Owner-only collection. Created when a real earning is recorded. No fake payment/earning records will be created.',
    ));
    items.add(CollectionInitStatus(
      path: 'offers',
      type: 'Collection',
      purpose: 'Worker offers for tasks.',
      status: signedIn ? 'Awaiting real application data' : 'Unknown (sign in required)',
      detail: 'Created when a real worker submits an offer. No fake offers will be created.',
    ));
    items.add(CollectionInitStatus(
      path: 'savedJobs',
      type: 'Collection',
      purpose: 'Worker saved jobs/bookmarks.',
      status: signedIn ? 'Awaiting real application data' : 'Unknown (sign in required)',
      detail: 'Owner-only collection. Created when a real user saves a job. No fake saved jobs will be created.',
    ));

    return items;
  }

  Future<void> _initializeSafeContainers() async {
    final uid = _uid;
    if (uid == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in first.')));
      return;
    }
    setState(() => _busy = true);
    try {
      // Safe: owner user profile doc (real owner context, no fake domain data).
      final userRef = _db.collection('users').doc(uid);
      final userSnap = await userRef.get();
      if (!userSnap.exists) {
        await userRef.set({
          'createdAt': DateTime.now().millisecondsSinceEpoch,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
          'initMetadata': {
            'source': 'dev_collection_initializer',
            'type': 'safe_owner_container',
            'createdAt': DateTime.now().millisecondsSinceEpoch,
          },
        }, SetOptions(merge: true));
      }

      // Safe: notifications container doc (no fake notification items).
      final notifRef = _db.collection('notifications').doc(uid);
      final notifSnap = await notifRef.get();
      if (!notifSnap.exists) {
        await notifRef.set({
          'ownerId': uid,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
          'type': 'container',
          'initMetadata': {
            'source': 'dev_collection_initializer',
            'type': 'safe_owner_container',
            'createdAt': DateTime.now().millisecondsSinceEpoch,
          },
        }, SetOptions(merge: true));
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Safe container initialization completed (where allowed).')));
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Initialization failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    if (!kDebugMode) {
      return Scaffold(
        backgroundColor: kSurface,
        appBar: kaamAppBar('Developer Utility'),
        body: Center(child: Text('Not available in release builds.', style: TextStyle(color: kGrey))),
      );
    }

    final initialized = _items.where((i) => i.status.toLowerCase().contains('initialized')).length;
    final awaiting = _items.where((i) => i.status.toLowerCase().contains('awaiting')).length;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(
        'Firebase Collection Init',
        actions: [
          IconButton(onPressed: _loading || _busy ? null : _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kGreen))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                      child: Text(
                        'Developer-only diagnostic/initialization utility (debug build). '
                        'It never creates fake users, tasks, offers, reviews, payments, earnings, chat messages, or saved jobs. '
                        'Collections requiring real domain events are marked as awaiting real application data.',
                        style: TextStyle(fontSize: 12, color: kDark, height: 1.4),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('Signed in UID: ${_uid ?? "not signed in"}', style: TextStyle(fontSize: 12, color: kGrey)),
                    const SizedBox(height: 6),
                    Text('Status summary: $initialized initialized/has docs, $awaiting awaiting real data, ${_items.length} total paths', style: TextStyle(fontSize: 12, color: kDark)),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                    ],
                    const SizedBox(height: 12),
                    PrimaryButton(
                      text: _busy ? 'Initializing...' : 'Initialize Safe Containers',
                      onPressed: _busy ? null : _initializeSafeContainers,
                    ),
                    const SizedBox(height: 16),
                    ..._items.map((item) {
                      final isInit = item.status.toLowerCase().contains('initialized');
                      final isAwaiting = item.status.toLowerCase().contains('awaiting');
                      final color = isInit ? kGreen : (isAwaiting ? const Color(0xFFC77700) : kGrey);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder), color: kCard),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(item.path, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kDark))),
                            Text(item.status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
                          ]),
                          const SizedBox(height: 4),
                          Text('${item.type} • ${item.purpose}', style: TextStyle(fontSize: 11, color: kGrey)),
                          const SizedBox(height: 4),
                          Text(item.detail, style: TextStyle(fontSize: 11, color: kDark, height: 1.3)),
                        ]),
                      );
                    }),
                  ],
                ),
              ),
      ),
    );
  }
}
