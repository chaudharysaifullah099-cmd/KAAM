import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../auth/session.dart';
import '../backend/worker_approval_backend_api.dart';

class AdminService {
  AdminService._();
  static final instance = AdminService._();

  final _db = FirebaseFirestore.instance;

  void _guard() {
    if (!UserSession.isAdmin) {
      throw StateError('Admin access required.');
    }
  }

  Future<int> _count(Query<Map<String, dynamic>> q) async {
    final agg = await q.count().get();
    return agg.count ?? 0;
  }

  Future<Map<String, int>> getStats() async {
    _guard();
    // Use aggregation/count queries (bounded) and count canonical tasks only (kind=client)
    // to avoid inflating totals with worker-visible open mirrors.
    final futures = <String, Future<int>>{
      'users': _count(_db.collection('users')),
      'clients': _count(_db.collection('users').where('role', isEqualTo: 'client')),
      'workers': _count(_db.collection('users').where('role', isEqualTo: 'worker')),
      'verifiedUsers': _count(_db.collection('users').where('verificationStatus', isEqualTo: 'verified')),
      'pendingVerifications': _count(_db.collection('users').where('verificationStatus', isEqualTo: 'pending')),
      'suspendedUsers': _count(_db.collection('users').where('accountStatus', isEqualTo: 'suspended')),
      'tasks': _count(_db.collection('tasks').where('kind', isEqualTo: 'client')),
      'jobs': _count(_db.collection('jobs')),
      'offers': _count(_db.collection('offers')),
      'reviews': _count(_db.collection('reviews')),
      'workerProfiles': _count(_db.collection('workers')),
      'reports': _count(_db.collection('reports')),
      'openReports': _count(_db.collection('reports').where('status', whereIn: ['open', 'reviewing'])),
      'disputes': _count(_db.collection('disputes')),
      'openDisputes': _count(_db.collection('disputes').where('status', whereIn: ['open', 'reviewing'])),
    };

    final entries = await Future.wait(futures.entries.map((e) async {
      try {
        return MapEntry(e.key, await e.value);
      } catch (_) {
        return MapEntry(e.key, -1);
      }
    }));
    final out = <String, int>{for (final e in entries) e.key: e.value};

    // Notification items are a collection group; count aggregation may not be available
    // on all SDK/runtime combos. Fall back to a bounded read (limit) and mark as approximate only if capped.
    try {
      final notifAgg = await _db.collectionGroup('items').count().get();
      out['notifications'] = notifAgg.count ?? 0;
    } catch (_) {
      try {
        final snap = await _db.collectionGroup('items').limit(1001).get();
        out['notifications'] = snap.docs.length;
        out['notificationsCapped'] = snap.docs.length >= 1001 ? 1 : 0;
      } catch (_) {
        out['notifications'] = -1;
      }
    }
    return out;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> usersStream({int limit = 200}) {
    _guard();
    return _db.collection('users').limit(limit).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> tasksStream({int limit = 100}) {
    _guard();
    // Canonical tasks only (kind=client). Excludes worker-visible open mirrors.
    return _db.collection('tasks').where('kind', isEqualTo: 'client').limit(limit).snapshots();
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
    final reasonText = (reason != null && reason.trim().isNotEmpty)
        ? reason.trim()
        : (action == 'reset' ? 'Admin reset from admin dashboard' : 'Admin decision from admin dashboard');
    if (WorkerApprovalBackendApi.instance.isConfigured) {
      await WorkerApprovalBackendApi.instance.setWorkerApproval(
        targetUserId: userId,
        action: action,
        reason: reasonText,
      );
      return;
    }
    final callable = FirebaseFunctions.instance.httpsCallable('setWorkerApproval');
    await callable.call(<String, dynamic>{
      'targetUserId': userId,
      'action': action,
      'reason': reasonText,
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
    if (WorkerApprovalBackendApi.instance.isConfigured) {
      await WorkerApprovalBackendApi.instance.reconcileWorkerApproval(targetUserId: userId);
      return;
    }
    final callable = FirebaseFunctions.instance.httpsCallable('reconcileWorkerApproval');
    await callable.call(<String, dynamic>{'targetUserId': userId});
  }

  Future<void> setAccountStatus({required String userId, required String status, String? reason}) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminSetAccountStatus');
    await callable.call(<String, dynamic>{
      'targetUserId': userId,
      'status': status,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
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
    if (WorkerApprovalBackendApi.instance.isConfigured) {
      await WorkerApprovalBackendApi.instance.reviewTask(taskId: taskId, action: action, reason: reason);
      return;
    }
    final callable = FirebaseFunctions.instance.httpsCallable('adminReviewTask');
    await callable.call(<String, dynamic>{'taskId': taskId, 'action': action, 'reason': reason});
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> withdrawalsStream({int limit = 100}) {
    _guard();
    return _db.collection('withdrawals').limit(limit).snapshots();
  }

  Future<void> resolveWithdrawal({
    required String withdrawalId,
    required String status,
    String payoutRef = '',
    String resolution = '',
  }) async {
    _guard();
    final callable = FirebaseFunctions.instance.httpsCallable('adminResolveWithdrawal');
    await callable.call(<String, dynamic>{
      'withdrawalId': withdrawalId,
      'status': status,
      if (payoutRef.trim().isNotEmpty) 'payoutRef': payoutRef.trim(),
      if (resolution.trim().isNotEmpty) 'resolution': resolution.trim(),
    });
  }
}
