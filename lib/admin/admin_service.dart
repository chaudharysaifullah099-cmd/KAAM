import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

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


  Future<Map<String, int>> getStats() async {
    _guard();
    final results = await Future.wait([
      _db.collection('users').get(),
      _db.collection('tasks').get(),
      _db.collection('jobs').get(),
      _db.collection('offers').get(),
      _db.collection('reviews').get(),
      _db.collection('workers').get(),
      _db.collection('reports').get(),
      _db.collection('disputes').get(),
    ]);
    final users = results[0];
    final tasks = results[1];
    final jobs = results[2];
    final offers = results[3];
    final reviews = results[4];
    final workers = results[5];
    final reports = results[6];
    final disputes = results[7];

    int clients = 0;
    int workerCount = 0;
    int verified = 0;
    int suspended = 0;
    int pendingVerifications = 0;
    for (final d in users.docs) {
      final data = d.data();
      final role = (data['role'] ?? '').toString();
      final v = (data['verificationStatus'] ?? '').toString();
      if (role == 'client') clients++;
      if (role == 'worker') workerCount++;
      if (v == 'verified') verified++;
      if (v == 'pending') pendingVerifications++;
      if ((data['accountStatus'] ?? '').toString() == 'suspended') suspended++;
    }

    int openReports = 0;
    for (final d in reports.docs) {
      final s = (d.data()['status'] ?? 'open').toString().toLowerCase();
      if (s == 'open' || s == 'reviewing') openReports++;
    }
    int openDisputes = 0;
    for (final d in disputes.docs) {
      final s = (d.data()['status'] ?? 'open').toString().toLowerCase();
      if (s == 'open' || s == 'reviewing') openDisputes++;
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
      'pendingVerifications': pendingVerifications,
      'suspendedUsers': suspended,
      'tasks': tasks.docs.length,
      'jobs': jobs.docs.length,
      'offers': offers.docs.length,
      'reviews': reviews.docs.length,
      'workerProfiles': workers.docs.length,
      'notifications': notifCount,
      'reports': reports.docs.length,
      'openReports': openReports,
      'disputes': disputes.docs.length,
      'openDisputes': openDisputes,
    };
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> usersStream({int limit = 200}) {
    _guard();
    return _db.collection('users').limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> tasksStream({int limit = 100}) {
    _guard();
    return _db.collection('tasks').limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> jobsStream({int limit = 100}) {
    _guard();
    return _db.collection('jobs').limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> offersStream({int limit = 100}) {
    _guard();
    return _db.collection('offers').limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> reviewsStream({int limit = 100}) {
    _guard();
    return _db.collection('reviews').limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> logsStream({int limit = 100}) {
    _guard();
    return _db.collection('admin_logs').orderBy('createdAtMs', descending: true).limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> reportsStream({int limit = 100}) {
    _guard();
    return _db.collection('reports').orderBy('createdAt', descending: true).limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> disputesStream({int limit = 100}) {
    _guard();
    return _db.collection('disputes').orderBy('createdAt', descending: true).limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> userAuditLogsStream(String userId, {int limit = 20}) {
    _guard();
    return _db
        .collection('admin_logs')
        .where('targetUserId', isEqualTo: userId)
        .orderBy('createdAtMs', descending: true)
        .limit(limit)
        .snapshots();
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> getUserAuditLogs(String userId, {int limit = 20}) async {
    _guard();
    try {
      final q = await _db
          .collection('admin_logs')
          .where('targetUserId', isEqualTo: userId)
          .orderBy('createdAtMs', descending: true)
          .limit(limit)
          .get();
      return q.docs;
    } catch (_) {
      // Fallback when composite index is missing: query by targetId field used in some logs.
      final q = await _db.collection('admin_logs').orderBy('createdAtMs', descending: true).limit(100).get();
      return q.docs.where((d) {
        final data = d.data();
        return (data['targetUserId'] ?? data['targetId'] ?? '').toString() == userId;
      }).take(limit).toList();
    }
  }

  Future<void> updateReportStatus({required String reportId, required String status, String resolution = ''}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('updateReportStatus');
    await callable.call(<String, dynamic>{
      'reportId': reportId,
      'status': status,
      'resolution': resolution,
    });
  }

  Future<void> updateDisputeStatus({required String disputeId, required String status, String resolution = ''}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('updateDisputeStatus');
    await callable.call(<String, dynamic>{
      'disputeId': disputeId,
      'status': status,
      'resolution': resolution,
    });
  }

  Future<void> setVerificationStatus({required String userId, required String status, String? reason}) async {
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
      'reason': (reason != null && reason.trim().isNotEmpty)
          ? reason.trim()
          : (action == 'reset' ? 'Admin reset from admin dashboard' : 'Admin decision from admin dashboard'),
    });
  }

  Future<void> setWorkerVerificationNote({required String userId, required String note}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminSetWorkerVerificationNote');
    await callable.call(<String, dynamic>{
      'targetUserId': userId,
      'note': note.trim(),
    });
  }

  Future<void> reconcileWorkerApproval({required String userId}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('reconcileWorkerApproval');
    await callable.call(<String, dynamic>{'targetUserId': userId});
  }

  Future<void> setAccountStatus({required String userId, required String status}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminSetAccountStatus');
    await callable.call(<String, dynamic>{'targetUserId': userId, 'status': status});
  }

  Future<void> deleteTask(String taskId) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminDeleteContent');
    await callable.call(<String, dynamic>{'targetType': 'task', 'targetId': taskId});
  }

  Future<void> deleteReview(String reviewId) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminDeleteContent');
    await callable.call(<String, dynamic>{'targetType': 'review', 'targetId': reviewId});
  }

  Future<void> deleteJob(String jobId) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminDeleteContent');
    await callable.call(<String, dynamic>{'targetType': 'job', 'targetId': jobId});
  }

  Future<void> reviewTask({required String taskId, required String action, String reason = ''}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminReviewTask');
    await callable.call(<String, dynamic>{'taskId': taskId, 'action': action, 'reason': reason});
  }
}
