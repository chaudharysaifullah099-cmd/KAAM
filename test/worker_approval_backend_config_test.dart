import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/backend/worker_approval_backend_config.dart';

void main() {
  group('WorkerApprovalBackendConfig', () {
    test('defaults to deployed Cloudflare Worker (no Spark callable fallback)', () {
      expect(WorkerApprovalBackendConfig.isConfigured, isTrue);
      expect(
        WorkerApprovalBackendConfig.normalizedBaseUrl,
        'https://kaam-worker-approval.chaudharysaifullah099.workers.dev',
      );
    });

    test('normalizedBaseUrl has no trailing slash', () {
      final v = WorkerApprovalBackendConfig.normalizedBaseUrl;
      expect(v.endsWith('/'), isFalse);
      expect(v.startsWith('https://'), isTrue);
    });
  });
}