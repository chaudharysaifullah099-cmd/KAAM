import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../backend/worker_approval_backend_api.dart';
import '../widgets/widgets.dart';
import 'admin_service.dart';

class AdminWorkerActions {
  const AdminWorkerActions({
    required this.canApprove,
    required this.canReject,
    required this.canReset,
    required this.canSuspend,
    required this.canReactivate,
    required this.showNotRequestedGuidance,
  });

  final bool canApprove;
  final bool canReject;
  final bool canReset;
  final bool canSuspend;
  final bool canReactivate;
  final bool showNotRequestedGuidance;

  static AdminWorkerActions forStatus({
    required String approvalStatus,
    required String accountStatus,
  }) {
    final approval = approvalStatus.trim().toLowerCase();
    final account = accountStatus.trim().toLowerCase().isEmpty
        ? 'active'
        : accountStatus.trim().toLowerCase();
    final isPending = approval == 'pending';
    final isApproved = approval == 'approved';
    final isRejected = approval == 'rejected';
    final isNotRequested = approval == 'not_requested' || approval.isEmpty || approval == 'unverified';
    final isSuspended = account == 'suspended';
    return AdminWorkerActions(
      canApprove: !isSuspended && isPending,
      canReject: !isSuspended && isPending,
      canReset: !isSuspended && isRejected,
      canSuspend: !isSuspended && isApproved,
      canReactivate: isSuspended,
      showNotRequestedGuidance: isNotRequested && !isSuspended,
    );
  }
}

class AdminWorkerManagementScreen extends StatefulWidget {
  const AdminWorkerManagementScreen({super.key});

  @override
  State<AdminWorkerManagementScreen> createState() => _AdminWorkerManagementScreenState();
}

class _AdminWorkerManagementScreenState extends State<AdminWorkerManagementScreen> {
  String _q = '';
  String _filter = 'pending'; // pending | approved | suspended | rejected | all
  int _limit = 100;

  String _norm(dynamic v) => (v ?? '').toString().trim().toLowerCase();

  bool _isWorker(Map<String, dynamic> d) => _norm(d['role']) == 'worker';

  String _approvalStatus(Map<String, dynamic> d) {
    final s = _norm(d['workerApprovalStatus'].toString().isEmpty ? d['verificationStatus'] : d['workerApprovalStatus']);
    if (s.isEmpty || s == 'unverified') return 'not_requested';
    return s;
  }

  String _accountStatus(Map<String, dynamic> d) {
    final s = _norm(d['accountStatus']);
    return s.isEmpty ? 'active' : s;
  }

  bool _matchesFilter(Map<String, dynamic> d) {
    final approval = _approvalStatus(d);
    final account = _accountStatus(d);
    switch (_filter) {
      case 'pending':
        return approval == 'pending';
      case 'approved':
        return approval == 'approved' && account != 'suspended';
      case 'suspended':
        return account == 'suspended';
      case 'rejected':
        return approval == 'rejected';
      case 'all':
        return true;
      default:
        return true;
    }
  }

  Future<String?> _promptReason(BuildContext context, {required String title, required String hint, bool requiredReason = false, String initial = ''}) async {
    final c = TextEditingController(text: initial);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          maxLines: 3,
          decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Continue')),
        ],
      ),
    );
    if (res == null) return null;
    if (requiredReason && res.trim().isEmpty) {
      if (context.mounted) showAppToast(context, 'Reason is required.');
      return null;
    }
    return res.trim();
  }

  Future<bool> _confirm(BuildContext context, {required String title, required String message, String ok = 'Confirm'}) async {
    final v = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
        ],
      ),
    );
    return v == true;
  }

  String _friendlyError(Object e) {
    if (e is FirebaseFunctionsException) {
      final code = e.code.trim();
      final msg = (e.message ?? '').trim();
      final details = e.details;
      final detailsText = details == null ? '' : details.toString().trim();
      final parts = <String>[
        if (code.isNotEmpty) code,
        if (msg.isNotEmpty) msg,
        if (detailsText.isNotEmpty && detailsText != msg) detailsText,
      ];
      if (parts.isNotEmpty) return parts.join(': ');
    }
    if (e is WorkerApprovalApiException) {
      final code = (e.code ?? '').trim();
      final msg = e.message.trim();
      final parts = <String>[
        if (code.isNotEmpty) code,
        if (msg.isNotEmpty) msg,
      ];
      if (parts.isNotEmpty) return parts.join(': ');
    }
    return e.toString();
  }

  Future<void> _runAction(BuildContext context, Future<void> Function() action, String success) async {
    try {
      await action();
      if (context.mounted) showAppToast(context, success);
    } catch (e) {
      if (context.mounted) {
        showAppToast(context, 'Action failed: ${_friendlyError(e)}');
      }
    }
  }

  Future<void> _approve(BuildContext context, String userId, String name) async {
    final reason = await _promptReason(context, title: 'Approve worker', hint: 'Optional note (saved in audit)');
    if (reason == null || !context.mounted) return;
    final ok = await _confirm(context, title: 'Approve worker?', message: 'Approve "$name" for worker verification? This will allow the worker to access protected worker features if account is active and profile is complete.');
    if (!ok || !context.mounted) return;
    await _runAction(context, () => AdminService.instance.setVerificationStatus(userId: userId, status: 'verified', reason: reason.isEmpty ? null : reason), 'Worker approved.');
  }

  Future<void> _reject(BuildContext context, String userId, String name) async {
    final reason = await _promptReason(context, title: 'Reject worker', hint: 'Rejection reason (required)', requiredReason: true);
    if (reason == null || !context.mounted) return;
    final ok = await _confirm(context, title: 'Reject worker?', message: 'Reject "$name"? A reason is required and will be recorded.');
    if (!ok || !context.mounted) return;
    await _runAction(context, () => AdminService.instance.setVerificationStatus(userId: userId, status: 'rejected', reason: reason), 'Worker rejected.');
  }

  Future<void> _reset(BuildContext context, String userId, String name) async {
    final reason = await _promptReason(context, title: 'Reset verification', hint: 'Optional note/reason');
    if (reason == null || !context.mounted) return;
    final ok = await _confirm(context, title: 'Reset verification?', message: 'Reset verification state for "$name" to not requested?');
    if (!ok || !context.mounted) return;
    await _runAction(context, () => AdminService.instance.setVerificationStatus(userId: userId, status: 'unverified', reason: reason.isEmpty ? 'Admin reset from worker management' : reason), 'Verification reset.');
  }

  Future<void> _suspend(BuildContext context, String userId, String name) async {
    final reason = await _promptReason(context, title: 'Suspend worker', hint: 'Suspension reason (required)', requiredReason: true);
    if (reason == null || !context.mounted) return;
    final ok = await _confirm(context, title: 'Suspend worker account?', message: 'Suspend "$name"? They will be blocked from submitting offers and accepting jobs. Active job history will be preserved.', ok: 'Suspend');
    if (!ok || !context.mounted) return;
    await _runAction(context, () => AdminService.instance.setAccountStatus(userId: userId, status: 'suspended', reason: reason), 'Worker suspended.');
  }

  Future<void> _reactivate(BuildContext context, String userId, String name) async {
    final reason = await _promptReason(context, title: 'Reactivate worker', hint: 'Optional note');
    if (reason == null || !context.mounted) return;
    final ok = await _confirm(context, title: 'Reactivate worker account?', message: 'Reactivate "$name"? This restores account access but does NOT auto-approve an unverified worker.', ok: 'Reactivate');
    if (!ok || !context.mounted) return;
    await _runAction(context, () => AdminService.instance.setAccountStatus(userId: userId, status: 'active', reason: reason.isEmpty ? null : reason), 'Worker reactivated.');
  }

  void _showDetails(BuildContext context, String userId, Map<String, dynamic> data) {
    final name = (data['name'] ?? 'Unknown').toString();
    final email = (data['email'] ?? '').toString();
    final city = (data['city'] ?? '').toString();
    final approval = _approvalStatus(data);
    final account = _accountStatus(data);
    final reason = (data['workerApprovalReason'] ?? data['rejectionReason'] ?? '').toString().trim();
    final suspensionReason = (data['accountStatusReason'] ?? data['suspensionReason'] ?? '').toString().trim();
    final reviewedBy = (data['workerApprovalReviewedBy'] ?? '').toString();
    final reviewedAt = data['workerApprovalReviewedAt'] ?? data['workerApprovalUpdatedAtMs'];
    final reviewedAtText = reviewedAt is num ? DateTime.fromMillisecondsSinceEpoch(reviewedAt.toInt()).toLocal().toString() : '';
    final reconcileRequired = data['workerApprovalReconcileRequired'] == true;
    final skills = data['skills'];
    final skillsText = skills is List ? skills.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).join(', ') : '';
    final docsRaw = data['verificationDocs'];
    final docs = docsRaw is List
        ? docsRaw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    final experience = (data['experience'] ?? '').toString().trim();
    final hourlyRate = (data['hourlyRate'] ?? '').toString().trim();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name),
        content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          _kv('UID', userId),
          _kv('Email', email.isEmpty ? '-' : email),
          _kv('City', city.isEmpty ? '-' : city),
          if (experience.isNotEmpty) _kv('Experience', experience),
          if (hourlyRate.isNotEmpty) _kv('Hourly rate', 'Rs. $hourlyRate'),
          _kv('Account status', account),
          _kv('Worker approval', approval),
          if (reason.isNotEmpty) _kv('Approval/rejection reason', reason),
          if (suspensionReason.isNotEmpty) _kv('Suspension reason', suspensionReason),
          if (reviewedBy.isNotEmpty) _kv('Reviewed by', reviewedBy),
          if (reviewedAtText.isNotEmpty) _kv('Reviewed at', reviewedAtText),
          _kv('Skills', skillsText.isEmpty ? '-' : skillsText),
          _kv('Reconcile required', reconcileRequired ? 'YES' : 'no'),
          if (docs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Verification documents (${docs.length}):', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: docs.map((doc) {
                final label = (doc['label'] ?? doc['type'] ?? 'Document').toString();
                final url = (doc['url'] ?? '').toString().trim();
                if (url.isEmpty) return const SizedBox.shrink();
                return GestureDetector(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (imgCtx) => Dialog(
                      backgroundColor: Colors.black,
                      child: InteractiveViewer(
                        child: Image.network(url, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          url,
                          width: 90,
                          height: 70,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 90,
                            height: 70,
                            color: Colors.black12,
                            child: const Icon(Icons.description_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(label, style: TextStyle(fontSize: 10, color: kGrey)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 8),
          Text('Actions are enforced server-side. Suspension does not delete jobs or chat history.', style: TextStyle(fontSize: 12, color: kGrey)),
        ]))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: RichText(text: TextSpan(style: TextStyle(color: kDark, fontSize: 13, height: 1.35), children: [TextSpan(text: '$k: ', style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: v)])),
  );

  Color _statusColor(String status) {
    switch (status) {
      case 'approved': return kGreen;
      case 'pending': return kNavy;
      case 'rejected': return const Color(0xFFD64545);
      case 'suspended': return const Color(0xFFD64545);
      default: return kGrey;
    }
  }

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(999), border: Border.all(color: color.withValues(alpha: 0.25))),
    child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
  );

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Worker management', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
          const SizedBox(height: 4),
          Text('Review worker verification requests and manage account access. Actions are server-authoritative.', style: TextStyle(fontSize: 12, color: kGrey)),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search worker name, email, UID'),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final entry in const {
              'pending': 'Pending',
              'approved': 'Approved',
              'suspended': 'Suspended',
              'rejected': 'Rejected',
              'all': 'All workers',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _filter == entry.key,
                onSelected: (_) => setState(() => _filter = entry.key),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.usersStream(limit: _limit),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load workers.\n${snap.error}', textAlign: TextAlign.center, style: TextStyle(color: kGrey))));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs.where((d) => _isWorker(d.data())).toList();
            final filtered = docs.where((d) {
              final data = d.data();
              if (!_matchesFilter(data)) return false;
              if (_q.isEmpty) return true;
              final name = _norm(data['name']);
              final email = _norm(data['email']);
              return name.contains(_q) || email.contains(_q) || d.id.toLowerCase().contains(_q);
            }).toList();
            filtered.sort((a, b) {
              final aa = _approvalStatus(a.data());
              final bb = _approvalStatus(b.data());
              int rank(String s) => switch (s) { 'pending' => 0, 'approved' => 1, 'rejected' => 2, 'not_requested' => 3, _ => 4 };
              final r = rank(aa).compareTo(rank(bb));
              if (r != 0) return r;
              return _norm(a.data()['name']).compareTo(_norm(b.data()['name']));
            });
            if (filtered.isEmpty) {
              return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_filter == 'pending' ? 'No workers are waiting for verification.' : 'No workers match this filter.', style: TextStyle(color: kGrey), textAlign: TextAlign.center)));
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final d = filtered[i];
                final data = d.data();
                final name = (data['name'] ?? 'Unknown').toString();
                final email = (data['email'] ?? '').toString();
                final city = (data['city'] ?? '').toString();
                final approval = _approvalStatus(data);
                final account = _accountStatus(data);
                final reason = (data['workerApprovalReason'] ?? data['rejectionReason'] ?? '').toString().trim();
                final suspensionReason = (data['accountStatusReason'] ?? data['suspensionReason'] ?? '').toString().trim();
                final actions = AdminWorkerActions.forStatus(approvalStatus: approval, accountStatus: account);
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark))),
                      _pill(account.toUpperCase(), account == 'suspended' ? const Color(0xFFD64545) : kGreen),
                    ]),
                    const SizedBox(height: 4),
                    Text(email.isEmpty ? '(no email)' : email, style: TextStyle(fontSize: 12, color: kGrey)),
                    if (city.isNotEmpty) Text(city, style: TextStyle(fontSize: 12, color: kGrey)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      _pill('Verification: $approval', _statusColor(approval)),
                      if (data['workerApprovalReconcileRequired'] == true) _pill('RECONCILE REQUIRED', const Color(0xFFD64545)),
                    ]),
                    if (actions.showNotRequestedGuidance)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Worker has not submitted a verification request yet. Approve/Reject actions will appear after the worker submits a verification request.',
                          style: TextStyle(fontSize: 12, color: kGrey),
                        ),
                      ),
                    if (reason.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Reason: $reason', style: TextStyle(fontSize: 12, color: kDark))),
                    if (suspensionReason.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Suspension reason: $suspensionReason', style: TextStyle(fontSize: 12, color: const Color(0xFFD64545)))),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton(onPressed: () => _showDetails(context, d.id, data), child: const Text('Details')),
                      if (actions.canApprove) OutlinedButton(onPressed: () => _approve(context, d.id, name), child: const Text('Approve')),
                      if (actions.canReject) OutlinedButton(onPressed: () => _reject(context, d.id, name), child: const Text('Reject')),
                      if (actions.canReset) OutlinedButton(onPressed: () => _reset(context, d.id, name), child: const Text('Reset')),
                      if (actions.canSuspend) FilledButton.tonal(onPressed: () => _suspend(context, d.id, name), child: const Text('Suspend')),
                      if (actions.canReactivate) FilledButton.tonal(onPressed: () => _reactivate(context, d.id, name), child: const Text('Reactivate')),
                    ]),
                    const SizedBox(height: 4),
                    Text('UID: ${d.id}', style: TextStyle(fontSize: 10, color: kGrey)),
                  ]),
                );
              },
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Row(children: [
          Text('Showing up to $_limit users (filtered to workers).', style: TextStyle(fontSize: 11, color: kGrey)),
          const Spacer(),
          TextButton(onPressed: () => setState(() => _limit += 100), child: const Text('Load more')),
        ]),
      ),
    ]);
  }
}
