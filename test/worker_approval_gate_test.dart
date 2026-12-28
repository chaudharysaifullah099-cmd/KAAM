import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/auth/session.dart';
import 'package:kaam/database/firestore_database_service.dart';

void main() {
  group('Worker approval gating (session)', () {
    setUp(UserSession.clear);

    test('fresh worker defaults are not approved and portal access is blocked', () {
      UserSession.signIn(email: 'worker@test.com', name: 'Worker One', role: 'worker');
      UserSession.saveProfile(role: 'worker');

      expect(UserSession.role, 'worker');
      expect(UserSession.isWorker, isTrue);
      expect(UserSession.workerApprovalStatus, 'not_requested');
      expect(UserSession.isWorkerApproved, isFalse);
      expect(UserSession.canAccessWorkerPortal, isFalse);
    });

    test('profile completion without approval keeps worker blocked', () {
      UserSession.signIn(email: 'worker@test.com', name: 'Worker One', role: 'worker');
      UserSession.saveProfile(
        role: 'worker',
        name: 'Worker One',
        city: 'Lahore',
        skills: {'Plumbing'},
      );
      UserSession.workerApprovalStatus = 'pending';
      UserSession.accountStatus = 'active';

      expect(UserSession.isWorkerProfileComplete, isTrue);
      expect(UserSession.isWorkerApproved, isFalse);
      expect(UserSession.canAccessWorkerPortal, isFalse);
    });

    test('verification request pending state keeps worker blocked', () {
      UserSession.signIn(email: 'worker@test.com', name: 'Worker One', role: 'worker');
      UserSession.saveProfile(
        role: 'worker',
        name: 'Worker One',
        city: 'Lahore',
        skills: {'Plumbing'},
      );
      UserSession.workerApprovalStatus = 'pending';

      expect(UserSession.isWorkerApproved, isFalse);
      expect(UserSession.canAccessWorkerPortal, isFalse);
    });

    test('rejected worker remains blocked', () {
      UserSession.signIn(email: 'worker@test.com', name: 'Worker One', role: 'worker');
      UserSession.saveProfile(
        role: 'worker',
        name: 'Worker One',
        city: 'Lahore',
        skills: {'Plumbing'},
      );
      UserSession.workerApprovalStatus = 'rejected';

      expect(UserSession.isWorkerApproved, isFalse);
      expect(UserSession.canAccessWorkerPortal, isFalse);
    });

    test('worker access is allowed only after admin approval', () {
      UserSession.signIn(email: 'worker@test.com', name: 'Worker One', role: 'worker');
      UserSession.saveProfile(
        role: 'worker',
        name: 'Worker One',
        city: 'Lahore',
        skills: {'Plumbing'},
      );
      UserSession.workerApprovalStatus = 'approved';
      UserSession.accountStatus = 'active';

      expect(UserSession.isWorkerApproved, isTrue);
      expect(UserSession.canAccessWorkerPortal, isTrue);
    });

    test('approved but suspended worker remains blocked', () {
      UserSession.signIn(email: 'worker@test.com', name: 'Worker One', role: 'worker');
      UserSession.saveProfile(
        role: 'worker',
        name: 'Worker One',
        city: 'Lahore',
        skills: {'Plumbing'},
      );
      UserSession.workerApprovalStatus = 'approved';
      UserSession.accountStatus = 'suspended';

      expect(UserSession.canAccessWorkerPortal, isFalse);
    });
  });

  group('Worker registration bootstrap fields', () {
    test('fresh worker registration initializes pending + unapproved', () {
      final fields = FirestoreDatabaseService.workerRegistrationBootstrapFields(
        const <String, dynamic>{},
        nowMs: 123456,
      );

      expect(fields['workerApprovalStatus'], 'pending');
      expect(fields['workerApproved'], false);
      expect(fields['verificationStatus'], 'pending');
      expect(fields['workerApprovalReason'], '');
      expect(fields['workerApprovalRequestedAt'], 123456);
      expect(fields.containsKey('workerApprovedAt'), isFalse);
    });

    test('profile completion without approval does not auto-approve existing pending worker', () {
      final fields = FirestoreDatabaseService.workerRegistrationBootstrapFields(
        const <String, dynamic>{
          'workerApprovalStatus': 'pending',
          'workerApproved': false,
          'verificationStatus': 'pending',
        },
        nowMs: 999,
      );

      expect(fields, isEmpty);
    });

    test('legacy Not verified worker is initialized to pending (not approved)', () {
      final fields = FirestoreDatabaseService.workerRegistrationBootstrapFields(
        const <String, dynamic>{
          'verificationStatus': 'Not verified',
        },
        nowMs: 555,
      );

      expect(fields['workerApprovalStatus'], 'pending');
      expect(fields['workerApproved'], false);
      expect(fields['verificationStatus'], 'pending');
    });

    test('admin-approved worker is not overwritten', () {
      final fields = FirestoreDatabaseService.workerRegistrationBootstrapFields(
        const <String, dynamic>{
          'workerApprovalStatus': 'approved',
          'workerApproved': true,
          'verificationStatus': 'approved',
        },
        nowMs: 777,
      );

      expect(fields, isEmpty);
    });

    test('rejected worker stays rejected (no auto-approval/reset)', () {
      final fields = FirestoreDatabaseService.workerRegistrationBootstrapFields(
        const <String, dynamic>{
          'workerApprovalStatus': 'rejected',
          'workerApproved': false,
          'verificationStatus': 'rejected',
        },
        nowMs: 777,
      );

      expect(fields, isEmpty);
    });
  });

  group('Open-task stale token refresh/retry', () {
    test('approved worker with stale token triggers proactive refresh decision', () {
      expect(
        FirestoreDatabaseService.shouldForceRefreshWorkerApprovalToken(
          sessionWorkerApproved: true,
          tokenWorkerApprovedClaim: false,
        ),
        isTrue,
      );
      expect(
        FirestoreDatabaseService.shouldForceRefreshWorkerApprovalToken(
          sessionWorkerApproved: true,
          tokenWorkerApprovedClaim: null,
        ),
        isTrue,
      );
    });

    test('token refresh succeeds and task query succeeds after permission-denied', () async {
      var queryCalls = 0;
      var refreshCalls = 0;
      final result = await FirestoreDatabaseService.runOpenTaskQueryWithTokenRefreshRetry<String>(
        query: () async {
          queryCalls++;
          if (queryCalls == 1) {
            throw Exception('permission-denied: stale token');
          }
          return 'ok';
        },
        forceRefreshToken: () async {
          refreshCalls++;
        },
        isDenied: (e) => e.toString().contains('permission-denied'),
      );

      expect(result, 'ok');
      expect(queryCalls, 2);
      expect(refreshCalls, 1);
    });

    test('token refresh fails (refresh throws) and does not retry indefinitely', () async {
      var queryCalls = 0;
      var refreshCalls = 0;

      await expectLater(
        FirestoreDatabaseService.runOpenTaskQueryWithTokenRefreshRetry<String>(
          query: () async {
            queryCalls++;
            throw Exception('permission-denied: stale token');
          },
          forceRefreshToken: () async {
            refreshCalls++;
            throw Exception('network refresh failed');
          },
          isDenied: (e) => e.toString().contains('permission-denied'),
        ),
        throwsA(predicate((e) => e.toString().contains('network refresh failed'))),
      );

      expect(queryCalls, 1);
      expect(refreshCalls, 1);
    });

    test('query still denied after refresh surfaces error (no infinite retry)', () async {
      var queryCalls = 0;
      var refreshCalls = 0;

      await expectLater(
        FirestoreDatabaseService.runOpenTaskQueryWithTokenRefreshRetry<String>(
          query: () async {
            queryCalls++;
            throw Exception('permission-denied: still denied');
          },
          forceRefreshToken: () async {
            refreshCalls++;
          },
          isDenied: (e) => e.toString().contains('permission-denied'),
        ),
        throwsA(predicate((e) => e.toString().contains('permission-denied'))),
      );

      expect(queryCalls, 2); // initial + single retry only
      expect(refreshCalls, 1);
    });

    test('non-permission error is not retried', () async {
      var queryCalls = 0;
      var refreshCalls = 0;

      await expectLater(
        FirestoreDatabaseService.runOpenTaskQueryWithTokenRefreshRetry<String>(
          query: () async {
            queryCalls++;
            throw Exception('unavailable');
          },
          forceRefreshToken: () async {
            refreshCalls++;
          },
          isDenied: (e) => e.toString().contains('permission-denied'),
        ),
        throwsA(predicate((e) => e.toString().contains('unavailable'))),
      );

      expect(queryCalls, 1);
      expect(refreshCalls, 0);
    });

    test('pending/rejected worker is not treated as approved for proactive refresh', () {
      UserSession.clear();
      UserSession.signIn(email: 'w@test.com', name: 'W', role: 'worker');
      UserSession.saveProfile(role: 'worker', name: 'W', city: 'Lahore', skills: {'Plumbing'});
      UserSession.workerApprovalStatus = 'pending';
      UserSession.accountStatus = 'active';
      expect(UserSession.canAccessWorkerPortal, isFalse);
      expect(
        FirestoreDatabaseService.shouldForceRefreshWorkerApprovalToken(
          sessionWorkerApproved: UserSession.isWorkerApproved,
          tokenWorkerApprovedClaim: false,
        ),
        isFalse,
      );

      UserSession.workerApprovalStatus = 'rejected';
      expect(UserSession.canAccessWorkerPortal, isFalse);
      expect(
        FirestoreDatabaseService.shouldForceRefreshWorkerApprovalToken(
          sessionWorkerApproved: UserSession.isWorkerApproved,
          tokenWorkerApprovedClaim: false,
        ),
        isFalse,
      );
    });

    test('permission-denied detector recognizes permission denied messages', () {
      expect(FirestoreDatabaseService.isPermissionDenied(Exception('permission-denied')), isTrue);
      expect(FirestoreDatabaseService.isPermissionDenied(Exception('PERMISSION_DENIED')), isTrue);
      expect(FirestoreDatabaseService.isPermissionDenied(Exception('unavailable')), isFalse);
    });
  });
}
