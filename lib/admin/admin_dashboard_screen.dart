import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../auth/session.dart';
import '../backend/worker_approval_backend_api.dart';
import '../welcome_screens/get_started_screen.dart';
import '../widgets/widgets.dart';
import 'admin_service.dart';
import 'admin_withdrawals_screen.dart';
import 'admin_worker_management_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _index = 0;

  Future<void> _signOut() async {
    try {
      await AuthService.instance.signOut();
    } catch (_) {}
    UserSession.clear();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const GetStartedScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    if (!UserSession.isAdmin) {
      return Scaffold(
        backgroundColor: kSurface,
        appBar: kaamAppBar('Admin'),
        body: const Center(child: Text('Admin access required.')),
      );
    }

    final pages = [
      const _OverviewTab(),
      const AdminWorkerManagementScreen(),
      const _UsersTab(),
      const _TasksTab(),
      const _JobsOffersTab(),
      const _ReviewsTab(),
      const _ReportsTab(),
      const _ActivityTab(),
    ];
    final titles = ['Overview', 'Worker Management', 'Users', 'Tasks', 'Jobs & Offers', 'Reviews', 'Reports', 'Activity'];

    return Scaffold(
      backgroundColor: kSurface,
      appBar: AppBar(
        backgroundColor: kSurface,
        elevation: 0,
        title: Text(titles[_index], style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kDark)),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: Icon(Icons.logout, color: kDark),
          ),
        ],
      ),
      body: SafeArea(child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Overview'),
          NavigationDestination(icon: Icon(Icons.verified_user_outlined), selectedIcon: Icon(Icons.verified_user), label: 'Workers'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Users'),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: 'Tasks'),
          NavigationDestination(icon: Icon(Icons.work_outline), selectedIcon: Icon(Icons.work), label: 'Jobs'),
          NavigationDestination(icon: Icon(Icons.star_outline), selectedIcon: Icon(Icons.star), label: 'Reviews'),
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Reports'),
          NavigationDestination(icon: Icon(Icons.history), selectedIcon: Icon(Icons.history), label: 'Activity'),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatefulWidget {
  const _OverviewTab();
  @override
  State<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<_OverviewTab> {
  late Future<Map<String, int>> _future;
  @override
  void initState() { super.initState(); _future = AdminService.instance.getStats(); }
  void _refresh() => setState(() { _future = AdminService.instance.getStats(); });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return FutureBuilder<Map<String, int>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Could not load admin stats.\n${snap.error}', textAlign: TextAlign.center, style: TextStyle(color: kGrey)),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _refresh, child: const Text('Retry')),
            ]),
          ));
        }
        final s = snap.data ?? {};
        String countLabel(String key) {
          final v = s[key];
          if (v == null || v < 0) return 'N/A';
          if (key == 'notifications' && (s['notificationsCapped'] ?? 0) == 1) return '1000+';
          return '$v';
        }
        Widget stat(String label, String value, IconData icon) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: kGreen, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
              Text(label, style: TextStyle(fontSize: 12, color: kGrey)),
            ])),
          ]),
        );
        return RefreshIndicator(
          onRefresh: () async { _refresh(); await _future; },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(children: [
                Expanded(child: Text('Platform overview', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark))),
                IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
              ]),
              Text('Live Firestore data. Admin access is enforced by Firebase custom claim + Firestore rules.', style: TextStyle(fontSize: 12, color: kGrey)),
              const SizedBox(height: 16),
              stat('Total users', countLabel('users'), Icons.groups_outlined),
              const SizedBox(height: 10),
              stat('Clients', countLabel('clients'), Icons.person_outline),
              const SizedBox(height: 10),
              stat('Workers', countLabel('workers'), Icons.handyman_outlined),
              const SizedBox(height: 10),
              stat('Pending verifications', countLabel('pendingVerifications'), Icons.hourglass_top_outlined),
              const SizedBox(height: 10),
              stat('Verified users', countLabel('verifiedUsers'), Icons.verified_outlined),
              const SizedBox(height: 10),
              stat('Suspended users', countLabel('suspendedUsers'), Icons.block_outlined),
              const SizedBox(height: 10),
              stat('Tasks (canonical, excludes mirrors)', countLabel('tasks'), Icons.assignment_outlined),
              const SizedBox(height: 10),
              stat('Jobs', countLabel('jobs'), Icons.work_outline),
              const SizedBox(height: 10),
              stat('Offers', countLabel('offers'), Icons.local_offer_outlined),
              const SizedBox(height: 10),
              stat('Reviews', countLabel('reviews'), Icons.star_outline),
              const SizedBox(height: 10),
              stat('Reports (open/reviewing)', countLabel('openReports'), Icons.flag_outlined),
              const SizedBox(height: 10),
              stat('Disputes (open/reviewing)', countLabel('openDisputes'), Icons.gavel_outlined),
              const SizedBox(height: 10),
              stat('Notification items', countLabel('notifications'), Icons.notifications_outlined),
              const SizedBox(height: 14),
              MenuTile(
                icon: Icons.account_balance_wallet_outlined,
                label: 'Manage Worker Withdrawals',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminWithdrawalsScreen()),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                child: Text(
                  'Single-admin note: only the Firebase Auth UID with custom claim admin=true is treated as admin. '
                  'Provision via backend/provision_admin.js (Admin SDK). Do not grant admin from the client app.',
                  style: TextStyle(fontSize: 12, color: kDark, height: 1.4),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _UsersTab extends StatefulWidget {
  const _UsersTab();
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  String _q = '';
  String _role = 'all';
  String _account = 'all';
  int _limit = 100;


  Future<void> _setVerification(BuildContext context, String userId, String status, {String? reason}) async {
    try {
      await AdminService.instance.setVerificationStatus(userId: userId, status: status, reason: reason);
      if (context.mounted) showAppToast(context, 'Verification updated to $status.');
    } catch (e) {
      if (context.mounted) showAppToast(context, 'Action failed: ${_friendlyAdminError(e)}');
    }
  }

  Future<void> _setAccountStatus(BuildContext context, String userId, String status, {String? reason}) async {
    try {
      await AdminService.instance.setAccountStatus(userId: userId, status: status, reason: reason);
      if (context.mounted) showAppToast(context, 'Account status updated to $status.');
    } catch (e) {
      if (context.mounted) showAppToast(context, 'Action failed: ${_friendlyAdminError(e)}');
    }
  }

  void _showUserDetails(BuildContext context, String userId, Map<String, dynamic> data) {
    final name = (data['name'] ?? 'Unknown').toString();
    final email = (data['email'] ?? '').toString();
    final role = (data['role'] ?? 'unknown').toString();
    final accountStatus = (data['accountStatus'] ?? 'active').toString();
    final verification = (data['verificationStatus'] ?? data['workerApprovalStatus'] ?? 'unverified').toString();
    final reconcileRequired = data['workerApprovalReconcileRequired'] == true;
    final reconcileReason = (data['workerApprovalReconcileReason'] ?? '').toString();
    final approvalNote = (data['workerApprovalNote'] ?? data['verificationNote'] ?? '').toString();
    final city = (data['city'] ?? '').toString();
    final updatedAt = data['workerApprovalUpdatedAtMs'] ?? data['verificationUpdatedAtMs'] ?? data['workerApprovalUpdatedAt'] ?? data['workerApprovalReviewedAt'];
    final updatedText = updatedAt is int ? DateTime.fromMillisecondsSinceEpoch(updatedAt).toLocal().toString() : (updatedAt is num ? DateTime.fromMillisecondsSinceEpoch(updatedAt.toInt()).toLocal().toString() : '');
    final reviewedBy = (data['workerApprovalReviewedBy'] ?? '').toString();
    final noteBy = (data['workerApprovalNoteUpdatedBy'] ?? '').toString();
    final noteAt = data['workerApprovalNoteUpdatedAt'];
    final noteAtText = noteAt is num ? DateTime.fromMillisecondsSinceEpoch(noteAt.toInt()).toLocal().toString() : '';
    final accountUpdatedBy = (data['accountStatusUpdatedBy'] ?? '').toString();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name),
        content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('UID: $userId', style: TextStyle(fontSize: 12, color: kGrey)),
          Text('Email: $email'),
          Text('Role: $role'),
          Text('City: ${city.isEmpty ? '-' : city}'),
          Text('Account: $accountStatus'),
          Text('Verification: $verification'),
          if (approvalNote.isNotEmpty) Text('Verification note: $approvalNote'),
          if (updatedText.isNotEmpty) Text('Status updated: $updatedText'),
          if (reviewedBy.isNotEmpty) Text('Reviewed by (UID): $reviewedBy'),
          if (noteBy.isNotEmpty || noteAtText.isNotEmpty) Text('Note updated: ${noteAtText.isEmpty ? '-' : noteAtText}${noteBy.isNotEmpty ? ' by $noteBy' : ''}'),
          Text('Reconcile required: ${reconcileRequired ? 'YES' : 'no'}', style: TextStyle(color: reconcileRequired ? const Color(0xFFD64545) : kDark, fontWeight: reconcileRequired ? FontWeight.w700 : FontWeight.w400)),
          if (reconcileReason.isNotEmpty) Text('Reconcile reason: $reconcileReason'),
          if (accountUpdatedBy.isNotEmpty) Text('Account status updated by: $accountUpdatedBy'),
          const SizedBox(height: 8),
          Text('Trusted approval/reconciliation is enforced server-side. Use Reconcile if state is inconsistent.', style: TextStyle(fontSize: 12, color: kGrey)),
          const SizedBox(height: 12),
          Text('Verification/status history (admin audit logs)', style: TextStyle(fontWeight: FontWeight.w700, color: kDark)),
          const SizedBox(height: 6),
          FutureBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
            future: AdminService.instance.getUserAuditLogs(userId, limit: 15),
            builder: (context, snap) {
              if (snap.hasError) return Text('History unavailable: ${snap.error}', style: TextStyle(fontSize: 12, color: kGrey));
              if (!snap.hasData) return const Padding(padding: EdgeInsets.all(8), child: SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)));
              final docs = snap.data!;
              if (docs.isEmpty) return Text('No admin audit entries found for this user.', style: TextStyle(fontSize: 12, color: kGrey));
              return Column(children: docs.map((d) {
                final m = d.data();
                final action = (m['action'] ?? '').toString();
                final by = (m['adminEmail'] ?? m['adminUid'] ?? '').toString();
                final reason = (m['reason'] ?? '').toString();
                final when = (m['createdAtMs'] is int) ? DateTime.fromMillisecondsSinceEpoch(m['createdAtMs'] as int).toLocal().toString() : '';
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(8), border: Border.all(color: kBorder)),
                  child: Text('$action${reason.isNotEmpty ? ' — $reason' : ''}\nBy: $by\n$when', style: TextStyle(fontSize: 11, color: kDark, height: 1.35)),
                );
              }).toList());
            },
          ),
        ]))),
        actions: [
          if (role == 'worker') TextButton(onPressed: () async {
            final note = await _promptForNote(context, title: 'Edit verification note', hint: 'Enter verification note (saved server-side, audited)', initial: approvalNote);
            if (note == null) return;
            if (note.isEmpty) { if (context.mounted) showAppToast(context, 'Note cannot be empty.'); return; }
            try { await AdminService.instance.setWorkerVerificationNote(userId: userId, note: note); if (ctx.mounted) Navigator.pop(ctx); if (context.mounted) showAppToast(context, 'Verification note saved.'); }
            catch (e) { if (context.mounted) showAppToast(context, 'Save note failed: ${_friendlyAdminError(e)}'); }
          }, child: const Text('Edit note')),
          if (role == 'worker') TextButton(onPressed: () async {
            final ok = await _confirmAdminAction(context, title: 'Reconcile worker approval?', message: 'This will re-check and reconcile Auth claim vs Firestore state for $name. Use only when reconcile is required or state is inconsistent.');
            if (!ok) return;
            try { await AdminService.instance.reconcileWorkerApproval(userId: userId); if (ctx.mounted) Navigator.pop(ctx); if (context.mounted) showAppToast(context, 'Reconciliation requested.'); }
            catch (e) { if (context.mounted) showAppToast(context, 'Reconcile failed: ${_friendlyAdminError(e)}'); }
          }, child: const Text('Reconcile')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: AdminService.instance.usersStream(limit: _limit),
      builder: (context, snap) {
        if (snap.hasError) return _err(snap.error);
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs.toList()
          ..sort((a, b) {
            final ar = (a.data()['role'] ?? '').toString();
            final br = (b.data()['role'] ?? '').toString();
            return ar.compareTo(br);
          });
        final q = _q.trim().toLowerCase();
        final filtered = docs.where((d) {
          final data = d.data();
          final name = (data['name'] ?? '').toString().toLowerCase();
          final email = (data['email'] ?? '').toString().toLowerCase();
          final role = (data['role'] ?? 'unknown').toString().toLowerCase();
          final account = (data['accountStatus'] ?? 'active').toString().toLowerCase();
          final matchesQ = q.isEmpty || name.contains(q) || email.contains(q) || d.id.toLowerCase().contains(q);
          final matchesRole = _role == 'all' || role == _role;
          final matchesAccount = _account == 'all' || account == _account;
          return matchesQ && matchesRole && matchesAccount;
        }).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(children: [
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name, email, UID'),
                onChanged: (v) => setState(() => _q = v),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [DropdownMenuItem(value: 'all', child: Text('All roles')), DropdownMenuItem(value: 'client', child: Text('Client')), DropdownMenuItem(value: 'worker', child: Text('Worker'))],
                  onChanged: (v) => setState(() => _role = v ?? 'all'),
                )),
                const SizedBox(width: 8),
                Expanded(child: DropdownButtonFormField<String>(
                  initialValue: _account,
                  decoration: const InputDecoration(labelText: 'Account'),
                  items: const [DropdownMenuItem(value: 'all', child: Text('All statuses')), DropdownMenuItem(value: 'active', child: Text('Active')), DropdownMenuItem(value: 'suspended', child: Text('Suspended'))],
                  onChanged: (v) => setState(() => _account = v ?? 'all'),
                )),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Text('${filtered.length} user(s) shown (limit $_limit)', style: TextStyle(fontSize: 12, color: kGrey)),
              const Spacer(),
              TextButton(onPressed: () => setState(() => _limit += 100), child: const Text('Load more')),
              TextButton(onPressed: () => setState(() { _q=''; _role='all'; _account='all'; _limit=100; }), child: const Text('Reset')),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(child: filtered.isEmpty ? _empty('No users match the current filters.') : ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final d = filtered[i];
              final data = d.data();
              final name = (data['name'] ?? 'Unknown').toString();
              final email = (data['email'] ?? '').toString();
              final role = (data['role'] ?? 'unknown').toString();
              final verification = (data['verificationStatus'] ?? 'unverified').toString();
              final accountStatus = (data['accountStatus'] ?? 'active').toString();
              final city = (data['city'] ?? '').toString();
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark))),
                    _pill(role.toUpperCase(), role == 'worker' ? kGreen : kNavy),
                  ]),
                  const SizedBox(height: 4),
                  Text(email, style: TextStyle(fontSize: 12, color: kGrey)),
                  if (city.isNotEmpty) Text(city, style: TextStyle(fontSize: 12, color: kGrey)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _pill('Account: $accountStatus', accountStatus == 'suspended' ? const Color(0xFFD64545) : kGreen),
                    _pill('Verification: $verification', verification == 'verified' ? kGreen : (verification == 'rejected' ? const Color(0xFFD64545) : kGrey)),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (role == 'worker') OutlinedButton(onPressed: () async { final note = await _promptForNote(context, title: 'Approve worker', hint: 'Optional note/reason (saved in audit/status)'); if (note == null || !context.mounted) return; final ok = await _confirmAdminAction(context, title: 'Approve worker?', message: 'Approve verification for $name?'); if (!ok || !context.mounted) return; await _setVerification(context, d.id, 'verified', reason: note); }, child: const Text('Verify')),
                    if (role == 'worker') OutlinedButton(onPressed: () async { final note = await _promptForNote(context, title: 'Reject worker', hint: 'Reason (required, visible in audit)'); if (note == null || !context.mounted) return; if (note.trim().isEmpty) { showAppToast(context, 'Rejection reason is required.'); return; } final ok = await _confirmAdminAction(context, title: 'Reject worker?', message: 'Reject verification for $name?'); if (!ok || !context.mounted) return; await _setVerification(context, d.id, 'rejected', reason: note.trim()); }, child: const Text('Reject')),
                    if (role == 'worker') OutlinedButton(onPressed: () async { final note = await _promptForNote(context, title: 'Reset verification', hint: 'Optional note/reason (saved in audit/status)'); if (note == null || !context.mounted) return; final ok = await _confirmAdminAction(context, title: 'Reset verification?', message: 'Reset verification state for $name?'); if (!ok || !context.mounted) return; await _setVerification(context, d.id, 'unverified', reason: note); }, child: const Text('Reset')),
                    OutlinedButton(onPressed: () => _showUserDetails(context, d.id, data), child: const Text('Details')),
                    OutlinedButton(
                      onPressed: () async {
                        final next = accountStatus == 'suspended' ? 'active' : 'suspended';
                        String? reason;
                        if (next == 'suspended') {
                          reason = await _promptForNote(context, title: 'Suspend account', hint: 'Suspension reason (required)');
                          if (reason == null || !context.mounted) return;
                          if (reason.trim().isEmpty) { showAppToast(context, 'Suspension reason is required.'); return; }
                        } else {
                          reason = await _promptForNote(context, title: 'Reactivate account', hint: 'Optional note');
                          if (reason == null || !context.mounted) return;
                        }
                        final ok = await _confirmAdminAction(context, title: '${next == 'suspended' ? 'Suspend' : 'Reactivate'} account?', message: 'This will set account status to "$next" for $name.${next == 'active' ? ' Reactivation does not auto-approve an unverified worker.' : ''}');
                        if (!ok) return;
                        if (context.mounted) await _setAccountStatus(context, d.id, next, reason: reason.trim().isEmpty ? null : reason.trim());
                      },
                      child: Text(accountStatus == 'suspended' ? 'Reactivate' : 'Suspend'),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text('UID: ${d.id}', style: TextStyle(fontSize: 10, color: kGrey)),
                ]),
              );
            },
          )),
        ]);
      },
    );
  }
}


class _TasksTab extends StatefulWidget {
  const _TasksTab();
  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  String _q = '';
  String _status = 'all';
  int _limit = 50;
  final Set<String> _busyTaskIds = <String>{};

  bool _isTaskBusy(String taskId) => _busyTaskIds.contains(taskId);

  void _setTaskBusy(String taskId, bool busy) {
    if (!mounted) return;
    setState(() {
      if (busy) {
        _busyTaskIds.add(taskId);
      } else {
        _busyTaskIds.remove(taskId);
      }
    });
  }

  Future<void> _approveTask(BuildContext context, {required String taskId, required String title}) async {
    if (_isTaskBusy(taskId)) return;
    final ok = await _confirmAdminAction(context, title: 'Approve task?', message: 'Approve "$title"? It will become visible to workers.', okText: 'Approve');
    if (!ok || !context.mounted) return;
    _setTaskBusy(taskId, true);
    try {
      await AdminService.instance.reviewTask(taskId: taskId, action: 'approve');
      if (context.mounted) showAppToast(context, 'Task approved.');
    } catch (e) {
      if (context.mounted) showAppToast(context, 'Approve failed: ${_friendlyAdminError(e)}');
    } finally {
      _setTaskBusy(taskId, false);
    }
  }

  Future<void> _rejectTask(BuildContext context, {required String taskId, required String title}) async {
    if (_isTaskBusy(taskId)) return;
    final reason = await _promptForNote(context, title: 'Reject task', hint: 'Reason (required)');
    if (reason == null || !context.mounted) return;
    if (reason.trim().isEmpty) {
      showAppToast(context, 'Rejection reason is required.');
      return;
    }
    final ok = await _confirmAdminAction(context, title: 'Reject task?', message: 'Reject "$title"? The client will see the rejection reason.', okText: 'Reject');
    if (!ok || !context.mounted) return;
    _setTaskBusy(taskId, true);
    try {
      await AdminService.instance.reviewTask(taskId: taskId, action: 'reject', reason: reason.trim());
      if (context.mounted) showAppToast(context, 'Task rejected.');
    } catch (e) {
      if (context.mounted) showAppToast(context, 'Reject failed: ${_friendlyAdminError(e)}');
    } finally {
      _setTaskBusy(taskId, false);
    }
  }

  Future<void> _showTaskDetails(BuildContext context, {required String taskId, required String title, required String status, required String owner, required String budget, required Map<String, dynamic> data}) async {
    final details = <String, dynamic>{'id': taskId, 'ownerId': owner, 'status': status, 'budget': budget, ...data};
    final entries = details.entries.where((e) => e.value != null && e.value.toString().trim().isNotEmpty && e.value.toString() != '[]' && e.value.toString() != '{}').toList();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Task details'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: entries.map((e) {
              final v = e.value;
              final text = (v is Map || v is List) ? v.toString() : v.toString();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: RichText(text: TextSpan(style: TextStyle(fontSize: 12, color: kDark, height: 1.35), children: [TextSpan(text: '${e.key}: ', style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: text)])),
              );
            }).toList()),
          ),
        ),
        actions: [
          if (status.trim().toLowerCase() == 'pending admin approval')
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _approveTask(context, taskId: taskId, title: title);
              },
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Approve'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A), foregroundColor: Colors.white),
            ),
          if (status.trim().toLowerCase() == 'pending admin approval')
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _rejectTask(context, taskId: taskId, title: title);
              },
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text('Reject'),
              style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626), side: const BorderSide(color: Color(0xFFDC2626))),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(children: [
          TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search tasks by title/owner/id', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: InputDecoration(labelText: 'Status', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('All')),
                DropdownMenuItem(value: 'pending admin approval', child: Text('Pending approval')),
                DropdownMenuItem(value: 'open', child: Text('Open')),
                DropdownMenuItem(value: 'accepted', child: Text('Accepted')),
                DropdownMenuItem(value: 'in_progress', child: Text('In progress')),
                DropdownMenuItem(value: 'pending_confirmation', child: Text('Pending confirmation')),
                DropdownMenuItem(value: 'completed', child: Text('Completed')),
                DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
                DropdownMenuItem(value: 'disputed', child: Text('Disputed')),
              ],
              onChanged: (v) => setState(() => _status = v ?? 'all'),
            )),
            const SizedBox(width: 8),
            TextButton(onPressed: () => setState(() { _q = ''; _status = 'all'; _limit = 50; }), child: const Text('Reset')),
          ]),
        ]),
      ),
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: AdminService.instance.tasksStream(limit: _limit),
        builder: (context, snap) {
          if (snap.hasError) return _err(snap.error);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          var docs = snap.data!.docs;
          if (_status != 'all') {
            docs = docs.where((d) {
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final s = (data['status'] ?? m['status'] ?? '').toString().toLowerCase();
              return s == _status;
            }).toList();
          }
          if (_q.isNotEmpty) {
            docs = docs.where((d) {
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final hay = '${m['title'] ?? ''} ${data['title'] ?? ''} ${data['ownerId'] ?? ''} ${d.id} ${data['status'] ?? m['status'] ?? ''} ${data['approvalStatus'] ?? ''}'.toLowerCase();
              return hay.contains(_q);
            }).toList();
          }
          if (docs.isEmpty) return _empty('No tasks match the current filters.');
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              if (i == docs.length) {
                return Center(child: OutlinedButton(onPressed: () => setState(() => _limit += 50), child: Text('Load more (showing ${docs.length}, limit $_limit)')));
              }
              final d = docs[i];
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final title = (m['title'] ?? data['title'] ?? 'Untitled task').toString();
              final status = (data['status'] ?? m['status'] ?? '').toString();
              final approval = (data['approvalStatus'] ?? '').toString();
              final owner = (data['ownerId'] ?? '').toString();
              final budget = (m['budget'] ?? data['budget'] ?? '').toString();
              final isPendingApproval = status.trim().toLowerCase() == 'pending admin approval';
              final isBusy = _isTaskBusy(d.id);
              return _adminCard(
                title: title,
                subtitle: 'Status: $status${approval.isNotEmpty ? ' • Approval: $approval' : ''}${budget.isNotEmpty ? ' • Budget: $budget' : ''}\nOwner: $owner\nID: ${d.id}',
                trailing: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (isPendingApproval)
                    FilledButton.icon(
                      onPressed: isBusy ? null : () => _approveTask(context, taskId: d.id, title: title),
                      icon: isBusy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(isBusy ? 'Processing...' : 'Approve'),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A), foregroundColor: Colors.white),
                    ),
                  if (isPendingApproval)
                    OutlinedButton.icon(
                      onPressed: isBusy ? null : () => _rejectTask(context, taskId: d.id, title: title),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFDC2626), side: const BorderSide(color: Color(0xFFDC2626))),
                    ),
                  OutlinedButton(
                    onPressed: () => _showTaskDetails(context, taskId: d.id, title: title, status: status, owner: owner, budget: budget, data: m),
                    child: const Text('View Details'),
                  ),
                  TextButton(
                    onPressed: isBusy
                        ? null
                        : () async {
                            final ok = await _confirmAdminAction(context, title: 'Delete task?', message: 'Delete "$title"? This cannot be undone.');
                            if (!ok) return;
                            try {
                              await AdminService.instance.deleteTask(d.id);
                              if (context.mounted) showAppToast(context, 'Task deleted.');
                            } catch (e) {
                              if (context.mounted) showAppToast(context, 'Delete failed: ${_friendlyAdminError(e)}');
                            }
                          },
                    child: const Text('Delete'),
                  ),
                ]),
              );
            },
          );
        },
      )),
    ]);
  }
}

class _JobsOffersTab extends StatefulWidget {
  const _JobsOffersTab();
  @override
  State<_JobsOffersTab> createState() => _JobsOffersTabState();
}

class _JobsOffersTabState extends State<_JobsOffersTab> {
  String _q = '';
  int _limit = 50;

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search jobs/offers', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true),
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: Text('Showing up to $_limit each', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: kGrey))), TextButton(onPressed: () => setState(() => _limit += 50), child: const Text('Load more'))]),
        const SizedBox(height: 8),
        Text('Jobs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.jobsStream(limit: _limit),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            var docs = snap.data!.docs;
            if (_q.isNotEmpty) {
              docs = docs.where((d) {
                final data = d.data();
                final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
                final hay = '${m['title'] ?? ''} ${data['ownerId'] ?? ''} ${m['status'] ?? ''} ${d.id}'.toLowerCase();
                return hay.contains(_q);
              }).toList();
            }
            if (docs.isEmpty) return _empty('No jobs match the current filters.');
            return Column(children: docs.map((d) {
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final title = (m['title'] ?? 'Job').toString();
              final status = (m['status'] ?? '').toString();
              final owner = (data['ownerId'] ?? '').toString();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _adminCard(
                  title: title,
                  subtitle: 'Status: $status\nWorker/owner: $owner\nID: ${d.id}',
                  trailing: Wrap(spacing: 4, children: [
                    TextButton(onPressed: () => _showDetails(context, 'Job', {'id': d.id, 'ownerId': owner, 'status': status, ...m}), child: const Text('Details')),
                    TextButton(
                      onPressed: () async {
                        final ok = await _confirmAdminAction(context, title: 'Delete job?', message: 'Delete "$title"? This cannot be undone.');
                        if (!ok) return;
                        try { await AdminService.instance.deleteJob(d.id); if (context.mounted) showAppToast(context, 'Job deleted.'); }
                        catch (e) { if (context.mounted) showAppToast(context, 'Delete failed: ${_friendlyAdminError(e)}'); }
                      },
                      child: const Text('Delete'),
                    ),
                  ]),
                ),
              );
            }).toList());
          },
        ),
        const SizedBox(height: 16),
        Text('Offers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.offersStream(limit: _limit),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            var docs = snap.data!.docs;
            if (_q.isNotEmpty) {
              docs = docs.where((d) {
                final data = d.data();
                final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
                final hay = '${m['taskTitle'] ?? m['title'] ?? ''} ${data['workerId'] ?? ''} ${data['taskOwnerId'] ?? ''} ${m['status'] ?? ''} ${d.id}'.toLowerCase();
                return hay.contains(_q);
              }).toList();
            }
            if (docs.isEmpty) return _empty('No offers match the current filters.');
            return Column(children: docs.map((d) {
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final title = (m['taskTitle'] ?? m['title'] ?? 'Offer').toString();
              final status = (m['status'] ?? '').toString();
              final worker = (data['workerId'] ?? m['workerId'] ?? '').toString();
              final owner = (data['taskOwnerId'] ?? '').toString();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _adminCard(
                  title: title,
                  subtitle: 'Status: $status\nWorker: $worker\nTask owner: $owner\nID: ${d.id}',
                  trailing: TextButton(onPressed: () => _showDetails(context, 'Offer', {'id': d.id, 'workerId': worker, 'taskOwnerId': owner, 'status': status, ...m}), child: const Text('Details')),
                ),
              );
            }).toList());
          },
        ),
      ],
    );
  }
}

class _ReportsTab extends StatefulWidget {
  const _ReportsTab();
  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  String _q = '';
  String _status = 'all';
  int _limit = 50;

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Column(children: [
        TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search reports', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true), onChanged: (v) => setState(() => _q = v.trim().toLowerCase())),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(initialValue: _status, decoration: InputDecoration(labelText: 'Status', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true), items: const [DropdownMenuItem(value: 'all', child: Text('All')), DropdownMenuItem(value: 'open', child: Text('Open')), DropdownMenuItem(value: 'reviewing', child: Text('Reviewing')), DropdownMenuItem(value: 'resolved', child: Text('Resolved')), DropdownMenuItem(value: 'rejected', child: Text('Rejected'))], onChanged: (v) => setState(() => _status = v ?? 'all'))),
          const SizedBox(width: 8),
          TextButton(onPressed: () => setState(() => _limit += 50), child: const Text('Load more')),
        ]),
      ])),
      Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Reports', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.reportsStream(limit: _limit),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            var docs = snap.data!.docs;
            if (_status != 'all') docs = docs.where((d) => (d.data()['status'] ?? 'open').toString().toLowerCase() == _status).toList();
            if (_q.isNotEmpty) docs = docs.where((d) { final data = d.data(); final hay = '${data['targetType'] ?? ''} ${data['targetId'] ?? ''} ${data['reason'] ?? ''} ${data['details'] ?? ''} ${data['reporterId'] ?? ''} ${d.id}'.toLowerCase(); return hay.contains(_q); }).toList();
            if (docs.isEmpty) return _empty('No reports match the current filters.');
            return Column(children: docs.map((d) {
              final data = d.data();
              final targetType = (data['targetType'] ?? '').toString();
              final targetId = (data['targetId'] ?? '').toString();
              final reason = (data['reason'] ?? '').toString();
              final details = (data['details'] ?? '').toString();
              final reporter = (data['reporterId'] ?? '').toString();
              final status = (data['status'] ?? 'open').toString();
              return Padding(padding: const EdgeInsets.only(bottom: 10), child: _adminCard(
                title: 'Report: $targetType',
                subtitle: 'Status: $status\nTarget: $targetId\nReporter: $reporter\nReason: $reason\n$details',
                trailing: Wrap(spacing: 4, children: [
                  TextButton(onPressed: () => _showDetails(context, 'Report', {'id': d.id, ...data}), child: const Text('Details')),
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      final ok = await _confirmAdminAction(context, title: 'Update report?', message: 'Set report status to "$v"?');
                      if (!ok) return;
                      try {
                        await AdminService.instance.updateReportStatus(reportId: d.id, status: v, resolution: 'Updated by admin from dashboard');
                        if (context.mounted) showAppToast(context, 'Report marked $v.');
                      } catch (e) { if (context.mounted) showAppToast(context, 'Update failed: ${_friendlyAdminError(e)}'); }
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'reviewing', child: Text('Mark reviewing')), PopupMenuItem(value: 'resolved', child: Text('Resolve')), PopupMenuItem(value: 'rejected', child: Text('Reject'))],
                  ),
                ]),
              ));
            }).toList());
          },
        ),
        const SizedBox(height: 16),
        Text('Disputes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.disputesStream(limit: _limit),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            var docs = snap.data!.docs;
            if (_status != 'all') docs = docs.where((d) => (d.data()['status'] ?? 'open').toString().toLowerCase() == _status).toList();
            if (_q.isNotEmpty) docs = docs.where((d) { final data = d.data(); final hay = '${data['taskId'] ?? ''} ${data['reason'] ?? ''} ${data['details'] ?? ''} ${data['reporterId'] ?? ''} ${d.id}'.toLowerCase(); return hay.contains(_q); }).toList();
            if (docs.isEmpty) return _empty('No disputes match the current filters.');
            return Column(children: docs.map((d) {
              final data = d.data();
              final taskId = (data['taskId'] ?? '').toString();
              final reason = (data['reason'] ?? '').toString();
              final details = (data['details'] ?? '').toString();
              final reporter = (data['reporterId'] ?? '').toString();
              final status = (data['status'] ?? 'open').toString();
              return Padding(padding: const EdgeInsets.only(bottom: 10), child: _adminCard(
                title: 'Dispute: $taskId',
                subtitle: 'Status: $status\nReporter: $reporter\nReason: $reason\n$details',
                trailing: Wrap(spacing: 4, children: [
                  TextButton(onPressed: () => _showDetails(context, 'Dispute', {'id': d.id, ...data}), child: const Text('Details')),
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      final ok = await _confirmAdminAction(context, title: 'Update dispute?', message: 'Set dispute status to "$v"?');
                      if (!ok) return;
                      try {
                        await AdminService.instance.updateDisputeStatus(disputeId: d.id, status: v, resolution: 'Updated by admin from dashboard');
                        if (context.mounted) showAppToast(context, 'Dispute marked $v.');
                      } catch (e) { if (context.mounted) showAppToast(context, 'Update failed: ${_friendlyAdminError(e)}'); }
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'reviewing', child: Text('Mark reviewing')), PopupMenuItem(value: 'resolved', child: Text('Resolve')), PopupMenuItem(value: 'rejected', child: Text('Reject'))],
                  ),
                ]),
              ));
            }).toList());
          },
        ),
      ])),
    ]);
  }
}

class _ReviewsTab extends StatefulWidget {
  const _ReviewsTab();
  @override
  State<_ReviewsTab> createState() => _ReviewsTabState();
}

class _ReviewsTabState extends State<_ReviewsTab> {
  String _q = '';
  int _limit = 50;
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Row(children: [
        Expanded(child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search reviews', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true), onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
        const SizedBox(width: 8),
        TextButton(onPressed: () => setState(() => _limit += 50), child: const Text('Load more')),
      ])),
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: AdminService.instance.reviewsStream(limit: _limit),
        builder: (context, snap) {
          if (snap.hasError) return _err(snap.error);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          var docs = snap.data!.docs;
          if (_q.isNotEmpty) {
            docs = docs.where((d) {
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final hay = '${m['name'] ?? ''} ${m['reviewerName'] ?? ''} ${m['text'] ?? ''} ${m['comment'] ?? ''} ${data['authorId'] ?? ''} ${d.id}'.toLowerCase();
              return hay.contains(_q);
            }).toList();
          }
          if (docs.isEmpty) return _empty('No reviews match the current filters.');
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final d = docs[i];
              final data = d.data();
              final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
              final name = (m['name'] ?? m['reviewerName'] ?? 'Review').toString();
              final text = (m['text'] ?? m['comment'] ?? '').toString();
              final rating = (m['rating'] ?? '').toString();
              final author = (data['authorId'] ?? '').toString();
              return _adminCard(
                title: name,
                subtitle: '${rating.isNotEmpty ? 'Rating: $rating\n' : ''}$text\nAuthor: $author\nID: ${d.id}',
                trailing: Wrap(spacing: 4, children: [
                  TextButton(onPressed: () => _showDetails(context, 'Review', {'id': d.id, 'authorId': author, ...m}), child: const Text('Details')),
                  TextButton(
                    onPressed: () async {
                      final ok = await _confirmAdminAction(context, title: 'Delete review?', message: 'Delete this review by "$name"? This cannot be undone.');
                      if (!ok) return;
                      try { await AdminService.instance.deleteReview(d.id); if (context.mounted) showAppToast(context, 'Review deleted.'); }
                      catch (e) { if (context.mounted) showAppToast(context, 'Delete failed: ${_friendlyAdminError(e)}'); }
                    },
                    child: const Text('Delete'),
                  ),
                ]),
              );
            },
          );
        },
      )),
    ]);
  }
}

class _ActivityTab extends StatefulWidget {
  const _ActivityTab();
  @override
  State<_ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<_ActivityTab> {
  String _q = '';
  String _action = 'all';
  int _limit = 50;
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Audit log', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 4),
        Text('Administrative actions recorded by the admin dashboard.', style: TextStyle(fontSize: 12, color: kGrey)),
        const SizedBox(height: 8),
        TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search action/target/admin', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true), onChanged: (v) => setState(() => _q = v.trim().toLowerCase())),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(initialValue: _action, decoration: InputDecoration(labelText: 'Action', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true), items: const [
            DropdownMenuItem(value: 'all', child: Text('All')),
            DropdownMenuItem(value: 'update_report_status', child: Text('Report status')),
            DropdownMenuItem(value: 'update_dispute_status', child: Text('Dispute status')),
            DropdownMenuItem(value: 'admin_set_account_status', child: Text('Account status')),
            DropdownMenuItem(value: 'admin_delete_content', child: Text('Delete content')),
            DropdownMenuItem(value: 'set_worker_approval', child: Text('Worker approval')),
          ], onChanged: (v) => setState(() => _action = v ?? 'all'))),
          const SizedBox(width: 8),
          TextButton(onPressed: () => setState(() => _limit += 50), child: const Text('Load more')),
        ]),
      ])),
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: AdminService.instance.logsStream(limit: _limit),
        builder: (context, snap) {
          if (snap.hasError) return _err(snap.error);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          var docs = snap.data!.docs;
          if (_action != 'all') docs = docs.where((d) => (d.data()['action'] ?? '').toString() == _action).toList();
          if (_q.isNotEmpty) docs = docs.where((d) { final data = d.data(); final hay = '${data['action'] ?? ''} ${data['targetType'] ?? ''} ${data['targetId'] ?? ''} ${data['adminEmail'] ?? ''} ${data['adminUid'] ?? ''} ${data['reason'] ?? ''}'.toLowerCase(); return hay.contains(_q); }).toList();
          if (docs.isEmpty) return _empty('No admin activity matches the current filters.');
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final d = docs[i];
              final data = d.data();
              final action = (data['action'] ?? '').toString();
              final target = (data['targetType'] ?? '').toString();
              final targetId = (data['targetId'] ?? '').toString();
              final by = (data['adminEmail'] ?? data['adminUid'] ?? '').toString();
              final when = (data['createdAtMs'] is int)
                  ? DateTime.fromMillisecondsSinceEpoch(data['createdAtMs'] as int).toLocal().toString()
                  : '';
              return _adminCard(title: action, subtitle: 'Target: $target $targetId\nBy: $by\n$when', trailing: TextButton(onPressed: () => _showDetails(context, 'Audit log', {'id': d.id, ...data}), child: const Text('Details')));
            },
          );
        },
      )),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
          child: Text(
            'Complaints: no complaint collection/feature exists in the current codebase, so there is nothing to manage yet. '
            'Notification monitoring: total notification item count is shown on Overview (live Firestore count).',
            style: TextStyle(fontSize: 12, color: kDark, height: 1.4),
          ),
        ),
      ),
    ]);
  }
}

Widget _adminCard({required String title, required String subtitle, Widget? trailing}) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark)),
      const SizedBox(height: 4),
      Text(subtitle, style: TextStyle(fontSize: 12, color: kGrey, height: 1.4)),
      if (trailing != null) ...[
        const SizedBox(height: 10),
        trailing,
      ],
    ]),
  );
}

Future<void> _showDetails(BuildContext context, String title, Map<String, dynamic> data) async {
  final entries = data.entries.where((e) => e.value != null && e.value.toString().trim().isNotEmpty && e.value.toString() != '[]' && e.value.toString() != '{}').toList();
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$title details'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: entries.map((e) {
            final v = e.value;
            final text = (v is Map || v is List) ? v.toString() : v.toString();
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: RichText(text: TextSpan(style: TextStyle(fontSize: 12, color: kDark, height: 1.35), children: [TextSpan(text: '${e.key}: ', style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: text)])),
            );
          }).toList()),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ),
  );
}

Future<String?> _promptForNote(BuildContext context, {required String title, required String hint, String initial = ''}) async {
  final c = TextEditingController(text: initial);
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, maxLines: 3, decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, null), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
      ],
    ),
  );
  c.dispose();
  return res;
}

Future<bool> _confirmAdminAction(BuildContext context, {required String title, required String message, String okText = 'Confirm'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(okText)),
      ],
    ),
  );
  return ok == true;
}

String _friendlyAdminError(Object e) {
  if (e is WorkerApprovalApiException) {
    final status = e.statusCode;
    final code = (e.code ?? '').trim();
    final msg = e.message.trim().isEmpty ? 'Request failed.' : e.message.trim();
    final lowerMsg = msg.toLowerCase();
    final lowerCode = code.toLowerCase();

    // Browser fetch failures are indistinguishable: could be CORS/preflight block OR real network issue.
    final isNetworkOrCors =
        lowerCode == 'network-cors' ||
        lowerCode == 'network-error' ||
        lowerCode == 'network-timeout' ||
        lowerCode == 'unexpected-client-error' ||
        lowerMsg.contains('failed to fetch') ||
        lowerMsg.contains('xmlhttprequest error');
    if (isNetworkOrCors) {
      if (lowerCode == 'network-timeout') {
        return 'Network timeout: $msg';
      }
      return 'Network/CORS error: $msg\n(This can happen if the backend is unreachable, blocked by network, or the backend CORS/preflight does not allow this app origin.)';
    }

    if (status == 401) return 'Unauthorized (401): $msg';
    if (status == 403) {
      if (lowerCode == 'cors') {
        return 'Forbidden/CORS origin blocked (403): $msg';
      }
      return 'Forbidden (403): $msg';
    }
    if (status != null && status >= 500) return 'Server error ($status): $msg';
    if (status != null && status >= 400) return 'Request error ($status): $msg';
    return code.isEmpty ? msg : '$msg ($code)';
  }
  if (e is FirebaseFunctionsException) {
    final code = e.code.trim();
    final msg = (e.message ?? '').trim();
    if (msg.isNotEmpty) return code.isEmpty ? msg : '$msg ($code)';
  }
  final msg = e.toString().trim();
  if (msg.toLowerCase() == 'failed to fetch' || msg.toLowerCase().contains('failed to fetch')) {
    return 'Network/CORS error: could not reach the backend. This can happen if the backend is unreachable or CORS/preflight does not allow this app origin.';
  }
  return msg;
}

Widget _pill(String text, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
    child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
  );
}

Widget _err(Object? e) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${e == null ? '' : _friendlyAdminError(e)}', style: TextStyle(color: kGrey))));
Widget _empty(String msg) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(msg, style: TextStyle(color: kGrey))));
