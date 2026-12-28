import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../widgets/widgets.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  bool _loading = true;
  bool _requesting = false;
  String? _error;
  Map<String, dynamic>? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        throw StateError('You must be signed in.');
      }
      final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (!mounted) return;
      setState(() {
        _profile = snap.data() ?? <String, dynamic>{};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _status() {
    final p = _profile ?? const {};
    final raw = (p['workerApprovalStatus'] ?? p['verificationStatus'] ?? 'not_requested').toString().trim().toLowerCase();
    if (raw.isEmpty) return 'not_requested';
    return raw;
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'approved':
      case 'verified':
        return 'Verified';
      case 'pending':
        return 'Pending admin review';
      case 'rejected':
        return 'Rejected';
      case 'not_requested':
      case 'unverified':
        return 'Not requested';
      default:
        return s;
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'approved':
      case 'verified':
        return kGreen;
      case 'pending':
        return const Color(0xFFC77700);
      case 'rejected':
        return const Color(0xFFD64545);
      default:
        return kGrey;
    }
  }

  Future<void> _requestVerification() async {
    if (_requesting) return;
    setState(() => _requesting = true);
    try {
      final res = await DatabaseService.instance.requestWorkerVerification();
      if (!mounted) return;
      final ok = res['ok'] == true;
      final msg = (res['message'] ?? (ok ? 'Verification request submitted.' : 'Could not submit request.')).toString();
      showAppToast(context, msg);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAppToast(context, 'Could not submit request: $e');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final status = _status();
    final reason = (_profile?['workerApprovalReason'] ?? _profile?['rejectionReason'] ?? '').toString().trim();
    final isWorker = (_profile?['role'] ?? '').toString().toLowerCase() == 'worker';

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Verification', actions: [
        IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
      ]),
      body: SafeArea(
        child: ResponsiveWrapper(
          child: _loading
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('Could not load verification status.\n$_error', textAlign: TextAlign.center, style: TextStyle(color: kGrey)),
                          const SizedBox(height: 10),
                          OutlinedButton(onPressed: _load, child: const Text('Retry')),
                        ]),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(0),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: kBorder),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Worker account verification', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
                            const SizedBox(height: 8),
                            Text('Admin reviews worker accounts before they can accept tasks. Submit a request when your profile is ready.', style: TextStyle(fontSize: 13, color: kGrey, height: 1.4)),
                            const SizedBox(height: 14),
                            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
                              Text('Status: ', style: TextStyle(fontSize: 13, color: kDark, fontWeight: FontWeight.w600)),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _statusColor(status).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(_statusLabel(status), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _statusColor(status))),
                              ),
                            ]),
                            if (reason.isNotEmpty && status == 'rejected') ...[
                              const SizedBox(height: 10),
                              Text('Admin reason:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                              const SizedBox(height: 4),
                              Text(reason, style: TextStyle(fontSize: 12, color: kGrey, height: 1.4)),
                            ],
                            const SizedBox(height: 16),
                            if (!isWorker)
                              Text('Only worker accounts can request worker verification.', style: TextStyle(fontSize: 12, color: kGrey))
                            else if (status == 'approved' || status == 'verified')
                              Text('Your account is verified. You can accept eligible tasks.', style: TextStyle(fontSize: 12, color: kGreen))
                            else if (status == 'pending')
                              Text('Your request is pending admin review. You will be notified when it is reviewed.', style: TextStyle(fontSize: 12, color: kGrey))
                            else
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _requesting ? null : _requestVerification,
                                  child: Text(_requesting ? 'Submitting...' : (status == 'rejected' ? 'Request re-review' : 'Request verification')),
                                ),
                              ),
                          ]),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
