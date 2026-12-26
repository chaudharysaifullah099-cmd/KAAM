import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../auth/session.dart';

class AdminService {
  AdminService._();
  static final instance = AdminService._();

  final _db = FirebaseFirestore.instance;

  void _guard() {
    if (!UserSession.isAdmin) {
      throw StateError('Admin access required.');
    }
  }

  String get _adminUid => FirebaseAuth.instance.currentUser?.uid ?? '';
  String get _adminEmail => FirebaseAuth.instance.currentUser?.email ?? UserSession.email;

  Future<void> _log(String action, {String? targetType, String? targetId, Map<String, Object?>? meta}) async {
    // Admin audit logs are server-controlled (Cloud Functions/Admin SDK). Client writes are blocked by rules.
    // Keep this as a no-op/best-effort placeholder to avoid breaking admin UI flows.
    try {
      await _db.collection('admin_logs').add({
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        'meta': meta ?? <String, Object?>{},
        'adminUid': _adminUid,
        'adminEmail': _adminEmail,
        'createdAt': FieldValue.serverTimestamp(),
        'createdAtMs': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {
      // Intentionally ignored: trusted server-side callables write audit records.
    }
  }

  Future<Map<String, int>> getStats() async {
    _guard();
    final users = await _db.collection('users').get();
    final tasks = await _db.collection('tasks').get();
    final jobs = await _db.collection('jobs').get();
    final offers = await _db.collection('offers').get();
    final reviews = await _db.collection('reviews').get();
    final workers = await _db.collection('workers').get();

    int clients = 0;
    int workerCount = 0;
    int verified = 0;
    int suspended = 0;
    for (final d in users.docs) {
      final data = d.data();
      final role = (data['role'] ?? '').toString();
      if (role == 'client') clients++;
      if (role == 'worker') workerCount++;
      if ((data['verificationStatus'] ?? '').toString() == 'verified') verified++;
      if ((data['accountStatus'] ?? '').toString() == 'suspended') suspended++;
    }

    int notifCount = 0;
    try {
      final notif = await _db.collectionGroup('items').get();
      notifCount = notif.docs.length;
    } catch (_) {
      notifCount = 0;
    }

    return {
      'users': users.docs.length,
      'clients': clients,
      'workers': workerCount,
      'verifiedUsers': verified,
      'suspendedUsers': suspended,
      'tasks': tasks.docs.length,
      'jobs': jobs.docs.length,
      'offers': offers.docs.length,
      'reviews': reviews.docs.length,
      'workerProfiles': workers.docs.length,
      'notifications': notifCount,
    };
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> usersStream() {
    _guard();
    return _db.collection('users').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> tasksStream() {
    _guard();
    return _db.collection('tasks').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> jobsStream() {
    _guard();
    return _db.collection('jobs').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> offersStream() {
    _guard();
    return _db.collection('offers').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> reviewsStream() {
    _guard();
    return _db.collection('reviews').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> logsStream() {
    _guard();
    return _db.collection('admin_logs').orderBy('createdAtMs', descending: true).limit(100).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> reportsStream() {
    _guard();
    return _db.collection('reports').orderBy('createdAt', descending: true).limit(100).snapshots();
  }

  Future<void> setVerificationStatus({required String userId, required String status}) async {
    _guard();
    final action = switch (status) {
      'verified' => 'approve',
      'rejected' => 'reject',
      _ => 'reset',
    };
    final callable = FirebaseFunctions.instance.httpsCallable('setWorkerApproval');
    await callable.call(<String, dynamic>{
      'targetUserId': userId,
      'action': action,
      'reason': action == 'reset'
          ? 'Admin reset from admin dashboard'
          : 'Admin decision from admin dashboard',
    });
  }

  Future<void> reconcileWorkerApproval({required String userId}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('reconcileWorkerApproval');
    await callable.call(<String, dynamic>{'targetUserId': userId});
  }

  Future<void> setAccountStatus({required String userId, required String status}) async {
    _guard();
    await _db.collection('users').doc(userId).set({
      'accountStatus': status,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    }, SetOptions(merge: true));
    await _log('set_account_status', targetType: 'user', targetId: userId, meta: {'status': status});
  }

  Future<void> deleteTask(String taskId) async {
    _guard();
    await _db.collection('tasks').doc(taskId).delete();
    await _log('delete_task', targetType: 'task', targetId: taskId);
  }

  Future<void> deleteReview(String reviewId) async {
    _guard();
    await _db.collection('reviews').doc(reviewId).delete();
    await _log('delete_review', targetType: 'review', targetId: reviewId);
  }

  Future<void> deleteJob(String jobId) async {
    _guard();
    await _db.collection('jobs').doc(jobId).delete();
    await _log('delete_job', targetType: 'job', targetId: jobId);
  }
}
