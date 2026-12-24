import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/widgets.dart';
import '../client_screens/sample_data.dart';
import '../worker_screens/worker_sample_data.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final totalTasks = myTasks.length;
    final open = myTasks.where((t) => t['status'] == 'Open').length;
    final completed = myTasks.where((t) => t['status'] == 'Completed').length;
    final workers = workerList.length;
    final jobs = myJobs.length;
    final reviews = appState.reviews.length;

    Widget stat(String label, String value, IconData icon) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder), color: kCard),
        child: Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: kGreen, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
            Text(label, style: TextStyle(fontSize: 12, color: kGrey)),
          ])),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Admin Dashboard'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Platform overview', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 4),
                Text('Basic admin summary based on current app data.', style: TextStyle(fontSize: 12, color: kGrey)),
                const SizedBox(height: 16),
                stat('Total tasks', '$totalTasks', Icons.assignment_outlined),
                const SizedBox(height: 10),
                stat('Open tasks', '$open', Icons.lock_open_outlined),
                const SizedBox(height: 10),
                stat('Completed tasks', '$completed', Icons.check_circle_outline),
                const SizedBox(height: 10),
                stat('Registered workers (loaded)', '$workers', Icons.people_outline),
                const SizedBox(height: 10),
                stat('Worker jobs/offers', '$jobs', Icons.work_outline),
                const SizedBox(height: 10),
                stat('Reviews', '$reviews', Icons.star_outline),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                  child: Text(
                    'Local summary only. This screen does not perform privileged admin operations. '
                    'For production admin controls (user management, moderation, payouts), use Firebase Auth custom claims and server-side/admin-only Firestore rules. '
                    'Do not grant admin access based on a client-side role value.',
                    style: TextStyle(fontSize: 12, color: kDark, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
