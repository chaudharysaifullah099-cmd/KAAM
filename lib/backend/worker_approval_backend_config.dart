class WorkerApprovalBackendConfig {
  const WorkerApprovalBackendConfig._();

  /// Base URL for the Cloudflare Worker approval backend.
  ///
  /// Example: `https://kaam-worker-approval.<subdomain>.workers.dev`
  /// Leave empty to use the legacy Firebase callable path (local/emulator fallback).
  static const String baseUrl = String.fromEnvironment(
    'KAAM_WORKER_APPROVAL_API_BASE_URL',
    defaultValue: '',
  );

  static bool get isConfigured => baseUrl.trim().isNotEmpty;

  static String get normalizedBaseUrl {
    final v = baseUrl.trim();
    if (v.isEmpty) return '';
    return v.endsWith('/') ? v.substring(0, v.length - 1) : v;
  }
}
