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

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {bool forceRefreshToken = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw WorkerApprovalApiException('You must be signed in.');
    }
    final token = await user.getIdToken(forceRefreshToken);
    if (token == null || token.isEmpty) {
      throw WorkerApprovalApiException('Could not get authentication token.');
    }
    final res = await http.post(
      _uri(path),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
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
    throw WorkerApprovalApiException(message, statusCode: res.statusCode, code: code, details: err['details']);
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

  Future<Map<String, dynamic>> submitOffer({required String taskId, required String price, required String message, required String workerName}) {
    return _post('/v1/worker/submit-offer', {
      'taskId': taskId,
      'price': price,
      'message': message,
      'workerName': workerName,
    });
  }
}
