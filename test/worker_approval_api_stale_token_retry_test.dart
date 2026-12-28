import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/backend/worker_approval_backend_api.dart';

void main() {
  group('WorkerApprovalBackendApi submit-offer stale token retry decision', () {
    test('retries once for stale approved-worker claim inconsistency', () {
      final e = WorkerApprovalApiException(
        'Worker approval state is inconsistent. Please sign in again or contact admin.',
        statusCode: 403,
        code: 'permission-denied',
      );
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(e), isTrue);
    });

    test('retries once for expired/invalid auth token (401 unauthenticated)', () {
      final expired = WorkerApprovalApiException(
        'Authentication token expired.',
        statusCode: 401,
        code: 'unauthenticated',
      );
      final invalid = WorkerApprovalApiException(
        'Invalid authentication token.',
        statusCode: 401,
        code: 'unauthenticated',
      );
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(expired), isTrue);
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(invalid), isTrue);
    });

    test('does not retry for pending/rejected/not-approved workers', () {
      final notApproved = WorkerApprovalApiException(
        'Worker account is not approved by admin.',
        statusCode: 403,
        code: 'permission-denied',
      );
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(notApproved), isFalse);
    });

    test('does not retry for suspended/inactive workers', () {
      final suspended = WorkerApprovalApiException(
        'Worker account is not active.',
        statusCode: 403,
        code: 'permission-denied',
      );
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(suspended), isFalse);
    });

    test('does not retry for reconciliation-required state', () {
      final reconcile = WorkerApprovalApiException(
        'Worker approval state requires reconciliation. Contact admin.',
        statusCode: 403,
        code: 'permission-denied',
      );
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(reconcile), isFalse);
    });

    test('does not retry for unrelated 403/400 errors', () {
      final other = WorkerApprovalApiException(
        'You cannot submit an offer on your own task.',
        statusCode: 403,
        code: 'permission-denied',
      );
      final badReq = WorkerApprovalApiException(
        'taskId is required.',
        statusCode: 400,
        code: 'invalid-argument',
      );
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(other), isFalse);
      expect(WorkerApprovalBackendApi.shouldRetrySubmitOfferAfterTokenRefresh(badReq), isFalse);
    });
  });
}
