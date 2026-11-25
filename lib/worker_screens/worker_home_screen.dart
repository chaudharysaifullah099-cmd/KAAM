import 'package:flutter/material.dart';

import '../client_screens/logout.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'browse_task_screen.dart';
import 'earning_screen.dart';
import 'kaam_score_card.dart';
import 'my_job_screen.dart';
import 'verification_screen.dart';
import 'worker_drawer.dart';
import 'worker_profile_screen.dart';
import 'worker_notification_screen.dart';
import 'worker_sample_data.dart';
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

  int countOf(String status) =>
      myJobs.where((j) => j['status'] == status).length;

  void open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Widget topBar() {
    return Row(
      children: [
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
        ),
        const SizedBox(width: 10),
        const KaamLogo(size: 36),
        const Spacer(),
        GestureDetector(
          onTap: () => open(const WorkerNotificationsScreen()),
          child: Stack(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kBorder),
                ),
                child: Icon(Icons.notifications_none,
                    size: 18, color: kDark),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD64545),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => open(const WorkerMyProfileScreen()),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: kGreen,
            child: Text(
              workerInitials,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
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
              Text(
                value,
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w700, color: kDark),
              ),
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
    return Scaffold(
      key: scaffoldKey,
      backgroundColor: kSurface,
      drawer: WorkerDrawer(onLogout: () => confirmLogout(context)),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                topBar(),
                const SizedBox(height: 20),
                Text(
                  'Hi, $workerFirstName 👋',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 2),
                Text(
                  'Ready to earn with your skills?',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 16),
                KaamScoreCard(
                  onVerifiedTap: () => open(const VerificationScreen()),
                ),
                const SizedBox(height: 12),
                AnimatedBuilder(
                  animation: appState,
                  builder: (context, _) => Row(
                    children: [
                      statCard('${countOf('Completed')}', 'Completed Tasks',
                          'Completed'),
                      const SizedBox(width: 10),
                      statCard('${countOf('In Progress')}', 'Active Tasks',
                          'In Progress'),
                    ],
                  ),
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
                            'Earnings History',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: kDark),
                          ),
                        ),
                        const Text(
                          'View details',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: kGreen),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Find Work',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
                ),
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
                    return SelectChip(
                      label: c,
                      selected: false,
                      onTap: () => open(BrowseTasksScreen(category: c)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: modes.map((m) {
                    return SelectChip(
                      label: m,
                      selected: false,
                      onTap: () => open(BrowseTasksScreen(mode: m)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                SectionHeader(
                  title: 'Recommended Tasks',
                  onSeeAll: () => open(const BrowseTasksScreen()),
                ),
                const SizedBox(height: 12),
                AnimatedBuilder(
                  animation: appState,
                  builder: (context, _) => Column(
                    children: sampleOpenTasks
                        .take(3)
                        .map((t) => WorkerTaskCard(task: t))
                        .toList(),
                  ),
                ),
                const SizedBox(height: 4),
                PrimaryButton(
                  text: 'Browse All Tasks',
                  onPressed: () => open(const BrowseTasksScreen()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}