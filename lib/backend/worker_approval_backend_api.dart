import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'worker_approval_backend_config.dart';

class WorkerApprovalApiException implements Exception {
  WorkerApprovalApiException(this.message, {this.statusCode, this.code, this.details});
  final String message;
  final int? statusCode;
  final String? code;
  final Object? details;
  @override
  String toString() => message;
}

class WorkerApprovalBackendApi {
  WorkerApprovalBackendApi._();
  static final instance = WorkerApprovalBackendApi._();

  bool get isConfigured => WorkerApprovalBackendConfig.isConfigured;

  Uri _uri(String path) {
    final base = WorkerApprovalBackendConfig.normalizedBaseUrl;
    if (base.isEmpty) {
      throw WorkerApprovalApiException('Worker approval backend is not configured.');
    }
    return Uri.parse('$base$path');
  }

  /// Returns true only for stale-token/claim failures where a single forced
  /// ID-token refresh may allow an already-approved worker to submit an offer.
  ///
  /// This intentionally excludes pending/rejected/suspended/reconciliation
  /// failures so we never refresh+retry for workers who are not approved.
  static bool shouldRetrySubmitOfferAfterTokenRefresh(WorkerApprovalApiException e) {
    final status = e.statusCode ?? 0;
    final code = (e.code ?? '').toLowerCase().trim();
    final msg = e.message.toLowerCase();

    // Never refresh for explicit non-approval / blocked states.
    if (msg.contains('not approved by admin')) return false;
    if (msg.contains('not active')) return false;
    if (msg.contains('requires reconciliation')) return false;
    if (msg.contains('suspended')) return false;
    if (msg.contains('pending')) return false;
    if (msg.contains('rejected')) return false;

    // Expired/invalid auth token: refresh once can recover.
    if (status == 401 && code == 'unauthenticated') {
      return true;
    }

    // Approved in Firestore but stale custom-claim token (server asks to sign in again).
    if (status == 403 && code == 'permission-denied') {
      final staleClaim =
          msg.contains('inconsistent') ||
          (msg.contains('sign in again') && msg.contains('approval'));
      if (staleClaim) return true;
    }

    return false;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {bool forceRefreshToken = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw WorkerApprovalApiException('You must be signed in.', code: 'unauthenticated');
    }
    String? token;
    try {
      token = await user.getIdToken(forceRefreshToken);
    } catch (e) {
      throw WorkerApprovalApiException(
        'Could not get authentication token. Please sign in again.',
        code: 'auth-token-error',
        details: e.toString(),
      );
    }
    if (token == null || token.isEmpty) {
      throw WorkerApprovalApiException('Could not get authentication token.', code: 'auth-token-error');
    }

    final uri = _uri(path);
    final http.Response res;
    try {
      res = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw WorkerApprovalApiException(
        'Request timed out while contacting the worker approval backend. Check your connection and try again.',
        code: 'network-timeout',
        details: {'url': uri.toString()},
      );
    } on http.ClientException catch (e) {
      final msg = e.message.trim();
      final lower = msg.toLowerCase();
      final isFetchFailure =
          lower == 'failed to fetch' ||
          lower.contains('failed to fetch') ||
          lower.contains('xmlhttprequest error');
      throw WorkerApprovalApiException(
        isFetchFailure
            ? 'Could not reach the worker approval backend ($uri). This is usually either a network/connectivity problem or a CORS/preflight block by the backend for this app origin.'
            : 'Network error while contacting the worker approval backend: $msg',
        code: isFetchFailure ? 'network-cors' : 'network-error',
        details: {
          'url': uri.toString(),
          'clientError': msg,
          'hint': isFetchFailure ? 'network-or-cors-preflight' : 'network',
        },
      );
    } catch (e) {
      final msg = e.toString();
      final lower = msg.toLowerCase();
      final looksLikeNetwork = lower.contains('failed to fetch') ||
          lower.contains('socketexception') ||
          lower.contains('xmlhttprequest error') ||
          lower.contains('connection refused') ||
          lower.contains('network is unreachable') ||
          lower.contains('handshakeexception');
      throw WorkerApprovalApiException(
        looksLikeNetwork
            ? 'Could not reach the worker approval backend ($uri). This may be a network/connectivity issue or a CORS/preflight block.'
            : 'Unexpected error while contacting the worker approval backend.',
        code: looksLikeNetwork ? 'network-cors' : 'unexpected-client-error',
        details: {'url': uri.toString(), 'error': msg},
      );
    }

    Map<String, dynamic> data = <String, dynamic>{};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        data = Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // ignore parse errors; handled below
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return data;
    }
    final err = (data['error'] is Map) ? Map<String, dynamic>.from(data['error'] as Map) : const <String, dynamic>{};
    final message = (err['message'] ?? data['message'] ?? 'Request failed (${res.statusCode}).').toString();
    final code = (err['code'] ?? '').toString();
    throw WorkerApprovalApiException(message, statusCode: res.statusCode, code: code.isEmpty ? null : code, details: err['details']);
  }

  Future<Map<String, dynamic>> requestWorkerVerification() {
    return _post('/v1/worker/request-verification', const {});
  }

  Future<Map<String, dynamic>> setWorkerApproval({required String targetUserId, required String action, String? reason}) {
    return _post('/v1/admin/worker-approval', {
      'targetUserId': targetUserId,
      'action': action,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
  }

  Future<Map<String, dynamic>> reconcileWorkerApproval({required String targetUserId}) {
    return _post('/v1/admin/reconcile-worker-approval', {'targetUserId': targetUserId});
  }

  Future<Map<String, dynamic>> submitOffer({required String taskId, required String price, required String message, required String workerName}) async {
    final body = <String, dynamic>{
      'taskId': taskId,
      'price': price,
      'message': message,
      'workerName': workerName,
    };
    try {
      return await _post('/v1/worker/submit-offer', body);
    } on WorkerApprovalApiException catch (e) {
      if (!shouldRetrySubmitOfferAfterTokenRefresh(e)) rethrow;
      // Bounded: force-refresh token once, then retry once.
      return _post('/v1/worker/submit-offer', body, forceRefreshToken: true);
    }
  }

  Future<Map<String, dynamic>> reviewTask({required String taskId, required String action, String reason = ''}) {
    return _post('/v1/admin/review-task', {
      'taskId': taskId,
      'action': action,
      'reason': reason,
    });
  }
}
