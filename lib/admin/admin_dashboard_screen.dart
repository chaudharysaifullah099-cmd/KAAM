import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../auth/session.dart';
import '../welcome_screens/get_started_screen.dart';
import '../widgets/widgets.dart';
import 'admin_service.dart';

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
      const _UsersTab(),
      const _TasksTab(),
      const _JobsOffersTab(),
      const _ReviewsTab(),
      const _ReportsTab(),
      const _ActivityTab(),
    ];
    final titles = ['Overview', 'Users', 'Tasks', 'Jobs & Offers', 'Reviews', 'Reports', 'Activity'];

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

class _OverviewTab extends StatelessWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return FutureBuilder<Map<String, int>>(
      future: AdminService.instance.getStats(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load admin stats.\n${snap.error}', textAlign: TextAlign.center, style: TextStyle(color: kGrey)),
          ));
        }
        final s = snap.data ?? {};
        Widget stat(String label, int value, IconData icon) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: kGreen, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$value', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
              Text(label, style: TextStyle(fontSize: 12, color: kGrey)),
            ])),
          ]),
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Platform overview', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 4),
            Text('Live Firestore data. Admin access is enforced by Firebase custom claim + Firestore rules.', style: TextStyle(fontSize: 12, color: kGrey)),
            const SizedBox(height: 16),
            stat('Total users', s['users'] ?? 0, Icons.groups_outlined),
            const SizedBox(height: 10),
            stat('Clients', s['clients'] ?? 0, Icons.person_outline),
            const SizedBox(height: 10),
            stat('Workers', s['workers'] ?? 0, Icons.handyman_outlined),
            const SizedBox(height: 10),
            stat('Verified users', s['verifiedUsers'] ?? 0, Icons.verified_outlined),
            const SizedBox(height: 10),
            stat('Suspended users', s['suspendedUsers'] ?? 0, Icons.block_outlined),
            const SizedBox(height: 10),
            stat('Tasks', s['tasks'] ?? 0, Icons.assignment_outlined),
            const SizedBox(height: 10),
            stat('Jobs', s['jobs'] ?? 0, Icons.work_outline),
            const SizedBox(height: 10),
            stat('Offers', s['offers'] ?? 0, Icons.local_offer_outlined),
            const SizedBox(height: 10),
            stat('Reviews', s['reviews'] ?? 0, Icons.star_outline),
            const SizedBox(height: 10),
            stat('Notification items', s['notifications'] ?? 0, Icons.notifications_outlined),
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
        );
      },
    );
  }
}

class _UsersTab extends StatelessWidget {
  const _UsersTab();

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: AdminService.instance.usersStream(),
      builder: (context, snap) {
        if (snap.hasError) return _err(snap.error);
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs.toList()
          ..sort((a, b) {
            final ar = (a.data()['role'] ?? '').toString();
            final br = (b.data()['role'] ?? '').toString();
            return ar.compareTo(br);
          });
        if (docs.isEmpty) return _empty('No users found.');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final d = docs[i];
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
                  OutlinedButton(onPressed: () => _setVerification(context, d.id, 'verified'), child: const Text('Verify')),
                  OutlinedButton(onPressed: () => _setVerification(context, d.id, 'rejected'), child: const Text('Reject')),
                  OutlinedButton(onPressed: () => _setVerification(context, d.id, 'unverified'), child: const Text('Reset')),
                  OutlinedButton(
                    onPressed: () => _setAccountStatus(context, d.id, accountStatus == 'suspended' ? 'active' : 'suspended'),
                    child: Text(accountStatus == 'suspended' ? 'Reactivate' : 'Suspend'),
                  ),
                ]),
                const SizedBox(height: 4),
                Text('UID: ${d.id}', style: TextStyle(fontSize: 10, color: kGrey)),
              ]),
            );
          },
        );
      },
    );
  }

  static Future<void> _setVerification(BuildContext context, String userId, String status) async {
    try {
      await AdminService.instance.setVerificationStatus(userId: userId, status: status);
      if (context.mounted) showAppToast(context, 'Verification updated to $status.');
    } catch (e) {
      if (context.mounted) showAppToast(context, 'Action failed: $e');
    }
  }

  static Future<void> _setAccountStatus(BuildContext context, String userId, String status) async {
    try {
      await AdminService.instance.setAccountStatus(userId: userId, status: status);
      if (context.mounted) showAppToast(context, 'Account status updated to $status.');
    } catch (e) {
      if (context.mounted) showAppToast(context, 'Action failed: $e');
    }
  }
}

class _TasksTab extends StatelessWidget {
  const _TasksTab();
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: AdminService.instance.tasksStream(),
      builder: (context, snap) {
        if (snap.hasError) return _err(snap.error);
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        if (docs.isEmpty) return _empty('No tasks found.');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final d = docs[i];
            final data = d.data();
            final m = (data['data'] is Map) ? Map<String, dynamic>.from(data['data']) : data;
            final title = (m['title'] ?? 'Untitled task').toString();
            final status = (m['status'] ?? data['kind'] ?? '').toString();
            final owner = (data['ownerId'] ?? '').toString();
            final budget = (m['budget'] ?? '').toString();
            return _adminCard(
              title: title,
              subtitle: 'Status: $status${budget.isNotEmpty ? ' • Budget: $budget' : ''}\nOwner: $owner',
              trailing: TextButton(
                onPressed: () async {
                  try {
                    await AdminService.instance.deleteTask(d.id);
                    if (context.mounted) showAppToast(context, 'Task deleted.');
                  } catch (e) {
                    if (context.mounted) showAppToast(context, 'Delete failed: $e');
                  }
                },
                child: const Text('Delete'),
              ),
            );
          },
        );
      },
    );
  }
}

class _JobsOffersTab extends StatelessWidget {
  const _JobsOffersTab();
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Jobs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.jobsStream(),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            if (docs.isEmpty) return _empty('No jobs found.');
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
                  subtitle: 'Status: $status\nWorker/owner: $owner',
                  trailing: TextButton(
                    onPressed: () async {
                      try { await AdminService.instance.deleteJob(d.id); if (context.mounted) showAppToast(context, 'Job deleted.'); }
                      catch (e) { if (context.mounted) showAppToast(context, 'Delete failed: $e'); }
                    },
                    child: const Text('Delete'),
                  ),
                ),
              );
            }).toList());
          },
        ),
        const SizedBox(height: 16),
        Text('Offers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.offersStream(),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            if (docs.isEmpty) return _empty('No offers found.');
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
                  subtitle: 'Status: $status\nWorker: $worker\nTask owner: $owner',
                ),
              );
            }).toList());
          },
        ),
      ],
    );
  }
}

class _ReportsTab extends StatelessWidget {
  const _ReportsTab();
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Reports', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.reportsStream(),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            if (docs.isEmpty) return _empty('No reports found.');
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
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    try {
                      await AdminService.instance.updateReportStatus(reportId: d.id, status: v, resolution: 'Updated by admin from dashboard');
                      if (context.mounted) showAppToast(context, 'Report marked $v.');
                    } catch (e) {
                      if (context.mounted) showAppToast(context, 'Update failed: $e');
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'reviewing', child: Text('Mark reviewing')),
                    PopupMenuItem(value: 'resolved', child: Text('Resolve')),
                    PopupMenuItem(value: 'rejected', child: Text('Reject')),
                  ],
                ),
              ));
            }).toList());
          },
        ),
        const SizedBox(height: 16),
        Text('Disputes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.disputesStream(),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            if (docs.isEmpty) return _empty('No disputes found.');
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
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    try {
                      await AdminService.instance.updateDisputeStatus(disputeId: d.id, status: v, resolution: 'Updated by admin from dashboard');
                      if (context.mounted) showAppToast(context, 'Dispute marked $v.');
                    } catch (e) {
                      if (context.mounted) showAppToast(context, 'Update failed: $e');
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'reviewing', child: Text('Mark reviewing')),
                    PopupMenuItem(value: 'resolved', child: Text('Resolve')),
                    PopupMenuItem(value: 'rejected', child: Text('Reject')),
                  ],
                ),
              ));
            }).toList());
          },
        ),
      ],
    );
  }
}

class _ReviewsTab extends StatelessWidget {
  const _ReviewsTab();
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: AdminService.instance.reviewsStream(),
      builder: (context, snap) {
        if (snap.hasError) return _err(snap.error);
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        if (docs.isEmpty) return _empty('No reviews found.');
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
              subtitle: '${rating.isNotEmpty ? 'Rating: $rating\n' : ''}$text\nAuthor: $author',
              trailing: TextButton(
                onPressed: () async {
                  try { await AdminService.instance.deleteReview(d.id); if (context.mounted) showAppToast(context, 'Review deleted.'); }
                  catch (e) { if (context.mounted) showAppToast(context, 'Delete failed: $e'); }
                },
                child: const Text('Delete'),
              ),
            );
          },
        );
      },
    );
  }
}

class _ActivityTab extends StatelessWidget {
  const _ActivityTab();
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Audit log', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 4),
        Text('Administrative actions recorded by the admin dashboard.', style: TextStyle(fontSize: 12, color: kGrey)),
        const SizedBox(height: 12),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AdminService.instance.logsStream(),
          builder: (context, snap) {
            if (snap.hasError) return _err(snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            if (docs.isEmpty) return _empty('No admin activity yet.');
            return Column(children: docs.map((d) {
              final data = d.data();
              final action = (data['action'] ?? '').toString();
              final target = (data['targetType'] ?? '').toString();
              final targetId = (data['targetId'] ?? '').toString();
              final by = (data['adminEmail'] ?? data['adminUid'] ?? '').toString();
              final when = (data['createdAtMs'] is int)
                  ? DateTime.fromMillisecondsSinceEpoch(data['createdAtMs'] as int).toLocal().toString()
                  : '';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _adminCard(title: action, subtitle: 'Target: $target $targetId\nBy: $by\n$when'),
              );
            }).toList());
          },
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
          child: Text(
            'Complaints: no complaint collection/feature exists in the current codebase, so there is nothing to manage yet. '
            'Notification monitoring: total notification item count is shown on Overview (live Firestore count).',
            style: TextStyle(fontSize: 12, color: kDark, height: 1.4),
          ),
        ),
      ],
    );
  }
}

Widget _adminCard({required String title, required String subtitle, Widget? trailing}) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark))),
        ?trailing,
      ]),
      const SizedBox(height: 4),
      Text(subtitle, style: TextStyle(fontSize: 12, color: kGrey, height: 1.4)),
    ]),
  );
}

Widget _pill(String text, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
    child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
  );
}

Widget _err(Object? e) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: $e', style: TextStyle(color: kGrey))));
Widget _empty(String msg) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(msg, style: TextStyle(color: kGrey))));

