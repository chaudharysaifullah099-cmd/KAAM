import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/admin/admin_worker_management_screen.dart';

void main() {
  group('AdminWorkerActions.forStatus', () {
    test('pending worker: approve/reject only (no suspend/reset/reactivate)', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: 'pending', accountStatus: 'active');
      expect(a.canApprove, isTrue);
      expect(a.canReject, isTrue);
      expect(a.canReset, isFalse);
      expect(a.canSuspend, isFalse);
      expect(a.canReactivate, isFalse);
      expect(a.showNotRequestedGuidance, isFalse);
    });

    test('approved active worker: suspend only', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: 'approved', accountStatus: 'active');
      expect(a.canApprove, isFalse);
      expect(a.canReject, isFalse);
      expect(a.canReset, isFalse);
      expect(a.canSuspend, isTrue);
      expect(a.canReactivate, isFalse);
      expect(a.showNotRequestedGuidance, isFalse);
    });

    test('suspended worker: reactivate only (preserves approval state in UI)', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: 'approved', accountStatus: 'suspended');
      expect(a.canApprove, isFalse);
      expect(a.canReject, isFalse);
      expect(a.canReset, isFalse);
      expect(a.canSuspend, isFalse);
      expect(a.canReactivate, isTrue);
      expect(a.showNotRequestedGuidance, isFalse);
    });

    test('rejected worker: reset/resubmission action only', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: 'rejected', accountStatus: 'active');
      expect(a.canApprove, isFalse);
      expect(a.canReject, isFalse);
      expect(a.canReset, isTrue);
      expect(a.canSuspend, isFalse);
      expect(a.canReactivate, isFalse);
      expect(a.showNotRequestedGuidance, isFalse);
    });

    test('not_requested worker: no approval action, guidance shown', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: 'not_requested', accountStatus: 'active');
      expect(a.canApprove, isFalse);
      expect(a.canReject, isFalse);
      expect(a.canReset, isFalse);
      expect(a.canSuspend, isFalse);
      expect(a.canReactivate, isFalse);
      expect(a.showNotRequestedGuidance, isTrue);
    });

    test('empty/unverified approval treated as not_requested', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: '', accountStatus: 'active');
      expect(a.showNotRequestedGuidance, isTrue);
      expect(a.canApprove, isFalse);
    });

    test('suspended pending worker still shows reactivate only', () {
      final a = AdminWorkerActions.forStatus(approvalStatus: 'pending', accountStatus: 'suspended');
      expect(a.canReactivate, isTrue);
      expect(a.canApprove, isFalse);
      expect(a.canReject, isFalse);
    });
  });
}
