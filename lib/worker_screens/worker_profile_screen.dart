import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/logout.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'my_job_screen.dart';
import 'verification_screen.dart';
import 'worker_edit_profile_screen.dart';
import 'worker_setting_screen.dart';

class WorkerMyProfileScreen extends StatefulWidget {
  const WorkerMyProfileScreen({super.key});

  @override
  State<WorkerMyProfileScreen> createState() => _WorkerMyProfileScreenState();
}

class _WorkerMyProfileScreenState extends State<WorkerMyProfileScreen> {
  bool _loading = true;
  int _completed = 0;
  int _active = 0;

  // Sample reviews placeholder remains until a real reviews source exists.
  static const reviews = <Map<String, String>>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final jobs = await DatabaseService.instance.getMyJobs();
      if (!mounted) return;
      int completed = 0;
      int active = 0;
      for (final j in jobs) {
        final s = (j['status'] ?? '').trim().toLowerCase().replaceAll(' ', '').replaceAll('_', '');
        if (s == 'completed') completed++;
        if (s == 'assigned' || s == 'inprogress' || s == 'completionrequested') active++;
      }
      setState(() {
        _completed = completed;
        _active = active;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen)).then((_) {
      if (mounted) _load();
    });
  }

  String get _name => UserSession.name.trim().isEmpty ? 'Worker' : UserSession.name.trim();
  String get _initials {
    final parts = _name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'W';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  List<String> get _skills {
    final list = UserSession.skills.toList();
    return list;
  }

  Widget statBox(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget heading(String text) {
    return Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final allReviews = [
      ...appState.reviews,
      ...reviews.map((r) => {'name': r['name']!, 'text': r['text']!}),
    ];

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Profile'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 40,
                      backgroundColor: kGreen,
                      child: Text(_initials, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(child: Text(_name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark))),
                  const SizedBox(height: 2),
                  Center(child: Text('Worker', style: TextStyle(fontSize: 13, color: kGrey))),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      statBox(_loading ? '...' : '$_completed', 'Completed Tasks'),
                      const SizedBox(width: 10),
                      statBox(_loading ? '...' : '$_active', 'Active Tasks'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Counts are based on real jobs assigned to you.', style: TextStyle(fontSize: 11, color: kGrey)),
                  const SizedBox(height: 20),
                  heading('Skills'),
                  const SizedBox(height: 8),
                  if (_skills.isEmpty)
                    Text('No skills added yet.', style: TextStyle(fontSize: 12, color: kGrey))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _skills.map((s) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(20)),
                          child: Text(s, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: kGreen)),
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 16),
                  heading('Reviews'),
                  const SizedBox(height: 8),
                  if (allReviews.isEmpty)
                    Text('No reviews yet.', style: TextStyle(fontSize: 12, color: kGrey))
                  else
                    ...allReviews.map((r) {
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r['name'] ?? '', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                            const SizedBox(height: 4),
                            Text(r['text'] ?? '', style: TextStyle(fontSize: 12, color: kGrey)),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  MenuTile(icon: Icons.edit_outlined, label: 'Edit Profile', onTap: () => open(context, const WorkerEditProfileScreen())),
                  MenuTile(icon: Icons.work_outline, label: 'My Jobs', onTap: () => open(context, const MyJobsScreen())),
                  MenuTile(icon: Icons.payments_outlined, label: 'Earnings', onTap: () => open(context, const EarningsScreen())),
                  MenuTile(icon: Icons.verified_user_outlined, label: 'Verification', onTap: () => open(context, const VerificationScreen())),
                  MenuTile(icon: Icons.settings_outlined, label: 'Settings', onTap: () => open(context, const WorkerSettingsScreen())),
                  const SizedBox(height: 8),
                  MenuTile(icon: Icons.logout, label: 'Log out', danger: true, onTap: () => confirmLogout(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
