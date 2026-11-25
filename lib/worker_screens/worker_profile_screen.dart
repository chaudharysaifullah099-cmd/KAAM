import 'package:flutter/material.dart';

import '../client_screens/logout.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'kaam_score_card.dart';
import 'my_job_screen.dart';
import 'verification_screen.dart';
import 'worker_edit_profile_screen.dart';
import 'worker_sample_data.dart';
import 'worker_setting_screen.dart';

class WorkerMyProfileScreen extends StatelessWidget {
  const WorkerMyProfileScreen({super.key});

  // Sample reviews. These will come from Firebase later.
  static const reviews = <Map<String, String>>[
    {'name': 'Ayesha K.', 'text': 'Delivered on time and the work was great.'},
    {'name': 'Usman R.', 'text': 'Very polite and easy to work with.'},
  ];

  void open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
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
            Text(
              value,
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget heading(String text) {
    return Text(
      text,
      style: TextStyle(
          fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final completed = myJobs.where((j) => j['status'] == 'Completed').length;
    final active = myJobs.where((j) => j['status'] == 'In Progress').length;
    final allReviews = [
      ...appState.reviews,
      ...reviews.map((r) => {
            'name': r['name']!,
            'text': r['text']!,
          }),
    ];

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Profile'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: kGreen,
                    child: Text(
                      workerInitials,
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    workerName,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: kDark),
                  ),
                ),
                const SizedBox(height: 2),
                Center(
                  child: Text(
                    'Worker',
                    style: TextStyle(fontSize: 13, color: kGrey),
                  ),
                ),
                const SizedBox(height: 16),
                KaamScoreCard(
                  onVerifiedTap: () => open(context, const VerificationScreen()),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    statBox('$completed', 'Completed Tasks'),
                    const SizedBox(width: 10),
                    statBox('$active', 'Active Tasks'),
                  ],
                ),
                const SizedBox(height: 20),
                heading('Skills'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: workerSkills.map((s) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: kLightGreen,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        s,
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: kGreen),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                heading('Reviews'),
                const SizedBox(height: 8),
                ...allReviews.map((r) {
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r['name']!,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: kDark),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          r['text']!,
                          style: TextStyle(fontSize: 12, color: kGrey),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 12),
                MenuTile(
                  icon: Icons.edit_outlined,
                  label: 'Edit Profile',
                  onTap: () => open(context, const WorkerEditProfileScreen()),
                ),
                MenuTile(
                  icon: Icons.work_outline,
                  label: 'My Jobs',
                  onTap: () => open(context, const MyJobsScreen()),
                ),
                MenuTile(
                  icon: Icons.payments_outlined,
                  label: 'Earnings',
                  onTap: () => open(context, const EarningsScreen()),
                ),
                MenuTile(
                  icon: Icons.verified_user_outlined,
                  label: 'Verification',
                  onTap: () => open(context, const VerificationScreen()),
                ),
                MenuTile(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap: () => open(context, const WorkerSettingsScreen()),
                ),
                const SizedBox(height: 8),
                MenuTile(
                  icon: Icons.logout,
                  label: 'Log out',
                  danger: true,
                  onTap: () => confirmLogout(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}