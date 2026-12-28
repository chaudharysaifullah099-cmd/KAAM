class WorkerApprovalBackendConfig {
  const WorkerApprovalBackendConfig._();

  /// Base URL for the Cloudflare Worker approval backend.
  ///
  /// Defaults to the deployed production worker so admin actions work on Spark
  /// (no Firebase Functions/Blaze) out of the box. Override with
  /// `--dart-define=KAAM_WORKER_APPROVAL_API_BASE_URL=...` (set to empty to
  /// explicitly use the legacy Firebase callable path for local emulator dev).
  static const String baseUrl = String.fromEnvironment(
    'KAAM_WORKER_APPROVAL_API_BASE_URL',
    defaultValue: 'https://kaam-worker-approval.chaudharysaifullah099.workers.dev',
  );

  static bool get isConfigured => baseUrl.trim().isNotEmpty;

  static String get normalizedBaseUrl {
    final v = baseUrl.trim();
    if (v.isEmpty) return '';
    return v.endsWith('/') ? v.substring(0, v.length - 1) : v;
  }
}
