import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/logout.dart';
import '../database/database_service.dart';
import '../profile_screens/setup_profile_screen.dart';
import '../widgets/widgets.dart';
import 'browse_task_screen.dart';
import 'earning_screen.dart';
import 'my_job_screen.dart';
import 'verification_screen.dart';
import 'worker_drawer.dart';
import 'worker_profile_screen.dart';
import 'worker_notification_screen.dart';
import 'worker_task_card.dart';

class WorkerHomeScreen extends StatefulWidget {
  const WorkerHomeScreen({super.key});

  @override
  State<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends State<WorkerHomeScreen> {
  final scaffoldKey = GlobalKey<ScaffoldState>();

  static const categories = ['Design', 'IT Support', 'Writing', 'Tutoring'];
  static const modes = ['Nearby', 'Remote'];

  bool _loading = true;
  String? _error;
  int _completedCount = 0;
  int _activeCount = 0;
  List<Map<String, String>> _openTasks = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await DatabaseService.instance.syncCurrentUser();
      if (!mounted) return;
      if (!UserSession.canAccessWorkerPortal) {
        setState(() {
          _loading = false;
          _completedCount = 0;
          _activeCount = 0;
          _openTasks = const [];
        });
        return;
      }
      final jobs = await DatabaseService.instance.getMyJobs();
      final open = await DatabaseService.instance.getOpenTasksForWorker();
      if (!mounted) return;
      final completed = jobs.where((j) => _normStatus(j) == 'completed').length;
      final active = jobs.where((j) {
        final s = _normStatus(j);
        return s == 'assigned' || s == 'inprogress' || s == 'completionrequested';
      }).length;
      setState(() {
        _completedCount = completed;
        _activeCount = active;
        _openTasks = open.take(3).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load worker dashboard. Pull to refresh or try again.';
      });
    }
  }

  static String _normStatus(Map<String, String> job) {
    return (job['status'] ?? '').toString().trim().toLowerCase().replaceAll(' ', '').replaceAll('_', '');
  }

  void open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen)).then((_) {
      if (mounted) _refresh();
    });
  }

  String get _workerFirstName {
    final name = UserSession.name.trim();
    if (name.isEmpty) return 'Worker';
    return name.split(RegExp(r'\s+')).first;
  }

  String get _workerInitials {
    final parts = UserSession.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'W';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  Widget _gateCard({
    required IconData icon,
    required String title,
    required String message,
    required String buttonText,
    required VoidCallback onPressed,
    String? secondaryText,
    VoidCallback? onSecondary,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: kGreen, size: 28),
        const SizedBox(height: 12),
        Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 8),
        Text(message, style: TextStyle(fontSize: 13, color: kGrey, height: 1.45)),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: PrimaryButton(text: buttonText, onPressed: onPressed)),
        if (secondaryText != null && onSecondary != null) ...[
          const SizedBox(height: 10),
          Center(
            child: TextButton(onPressed: onSecondary, child: Text(secondaryText)),
          ),
        ],
      ]),
    );
  }

  Widget _buildGate() {
    final profileComplete = UserSession.isWorkerProfileComplete;
    final status = UserSession.workerApprovalStatus.trim().toLowerCase();
    final reason = UserSession.workerApprovalReason.trim();
    final accountSuspended = UserSession.isAccountSuspended;
    final accountReason = UserSession.accountStatusReason.trim();

    if (accountSuspended) {
      final reasonText = accountReason.isEmpty ? '' : '\n\nReason: $accountReason';
      return _gateCard(
        icon: Icons.block_outlined,
        title: 'Account suspended',
        message:
            'Your worker account is currently suspended. You cannot access protected worker features, submit offers, or accept jobs while suspended. Contact support/admin if you believe this is a mistake.$reasonText',
        buttonText: 'Refresh status',
        onPressed: _refresh,
      );
    }

    if (!profileComplete) {
      return _gateCard(
        icon: Icons.person_outline,
        title: 'Complete your worker profile',
        message: 'To use the Worker Portal, complete your required profile details (name, city, and at least one skill). After that, submit your account for admin verification.',
        buttonText: 'Complete Profile',
        onPressed: () => open(const SetupProfileScreen(role: 'worker')),
        secondaryText: 'Refresh status',
        onSecondary: _refresh,
      );
    }

    if (status == 'pending') {
      return _gateCard(
        icon: Icons.hourglass_top_rounded,
        title: 'Verification pending',
        message: 'Your worker profile is complete and your verification request is pending admin review. You can access the Worker Portal after an admin approves your account.',
        buttonText: 'View Verification Status',
        onPressed: () => open(const VerificationScreen()),
        secondaryText: 'Refresh status',
        onSecondary: _refresh,
      );
    }

    if (status == 'rejected') {
      final reasonText = reason.isEmpty ? '' : '\n\nAdmin reason: $reason';
      return _gateCard(
        icon: Icons.error_outline,
        title: 'Verification rejected',
        message: 'Your worker verification request was rejected. You cannot access protected worker features until your account is approved.$reasonText',
        buttonText: 'View / Request Re-review',
        onPressed: () => open(const VerificationScreen()),
        secondaryText: 'Refresh status',
        onSecondary: _refresh,
      );
    }

    // not_requested / unknown
    return _gateCard(
      icon: Icons.verified_user_outlined,
      title: 'Admin verification required',
      message: 'Your worker profile is complete. Submit a verification request for admin review. Worker Portal features remain locked until an admin approves your account.',
      buttonText: 'Go to Verification',
      onPressed: () => open(const VerificationScreen()),
      secondaryText: 'Refresh status',
      onSecondary: _refresh,
    );
  }

  Widget topBar({required bool gated}) {
    return Row(
      children: [
        if (!gated)
          GestureDetector(
            onTap: () => scaffoldKey.currentState?.openDrawer(),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kBorder),
              ),
              child: Icon(Icons.menu, size: 20, color: kDark),
            ),
          )
        else
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: kBorder),
            ),
            child: Icon(Icons.lock_outline, size: 18, color: kGrey),
          ),
        const SizedBox(width: 10),
        const KaamLogo(size: 36),
        const Spacer(),
        if (!gated)
          GestureDetector(
            onTap: () => open(const WorkerNotificationsScreen()),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kBorder),
              ),
              child: Icon(Icons.notifications_none, size: 18, color: kDark),
            ),
          ),
        if (!gated) const SizedBox(width: 10),
        GestureDetector(
          onTap: () => open(const WorkerMyProfileScreen()),
          child: UserAvatar(
            imageUrl: UserSession.profileImageUrl,
            initials: _workerInitials,
            radius: 18,
            showOnlineDot: !gated,
            isOnline: UserSession.isOnline,
          ),
        ),
      ],
    );
  }

  Widget statCard(String value, String label, String filter) {
    return Expanded(
      child: GestureDetector(
        onTap: () => open(MyJobsScreen(initialFilter: filter)),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kDark)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 11, color: kGrey)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final gated = !UserSession.canAccessWorkerPortal;

    return Scaffold(
      key: scaffoldKey,
      backgroundColor: kSurface,
      drawer: gated ? null : WorkerDrawer(onLogout: () => confirmLogout(context)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  topBar(gated: gated),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Hi, $_workerFirstName 👋',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kDark),
                        ),
                      ),
                      if (!gated) ...[
                        const SizedBox(width: 8),
                        const VerifiedBadge(compact: true),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    gated ? 'Complete verification to access worker features.' : 'Ready to earn with your skills?',
                    style: TextStyle(fontSize: 13, color: kGrey),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (gated) ...[
                    _buildGate(),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Text(_error!, style: TextStyle(fontSize: 12, color: kGrey)),
                  ] else ...[
                    if (_error != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: kBorder),
                          color: kCard,
                        ),
                        child: Text(_error!, style: TextStyle(fontSize: 12, color: kGrey)),
                      ),
                    Row(
                      children: [
                        statCard('$_completedCount', 'Completed Tasks', 'Completed'),
                        const SizedBox(width: 10),
                        statCard('$_activeCount', 'Active Tasks', 'Active'),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 10,
                            color: UserSession.isOnline ? const Color(0xFF22C55E) : kGrey,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              UserSession.isOnline ? 'You are Online · Receiving job alerts' : 'You are Offline',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark),
                            ),
                          ),
                          Switch(
                            value: UserSession.isOnline,
                            activeThumbColor: kGreen,
                            onChanged: (v) async {
                              setState(() => UserSession.isOnline = v);
                              await DatabaseService.instance.saveAvailability(isOnline: v);
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Active includes Assigned, In Progress, and Completion Requested jobs assigned to you.',
                      style: TextStyle(fontSize: 11, color: kGrey),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () => open(const EarningsScreen()),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: kBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Earnings & Wallet',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark),
                              ),
                            ),
                            const Text('View details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kGreen)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('Find Work', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
                    const SizedBox(height: 12),
                    SearchBox(
                      hint: 'Search tasks by skill or keyword',
                      onSubmitted: (text) {
                        final q = text.trim();
                        if (q.isEmpty) return;
                        open(BrowseTasksScreen(query: q));
                      },
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((c) {
                        return SelectChip(label: c, selected: false, onTap: () => open(BrowseTasksScreen(category: c)));
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: modes.map((m) {
                        return SelectChip(label: m, selected: false, onTap: () => open(BrowseTasksScreen(mode: m)));
                      }).toList(),
                    ),
                    const SizedBox(height: 24),
                    SectionHeader(title: 'Recommended Tasks', onSeeAll: () => open(const BrowseTasksScreen())),
                    const SizedBox(height: 12),
                    if (_openTasks.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder), color: kCard),
                        child: Text('No open tasks available right now.', style: TextStyle(fontSize: 13, color: kGrey)),
                      )
                    else
                      ..._openTasks.map((t) => WorkerTaskCard(task: t)),
                    const SizedBox(height: 4),
                    PrimaryButton(text: 'Browse All Tasks', onPressed: () => open(const BrowseTasksScreen())),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
