import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../widgets/widgets.dart';

class WorkerHomeScreen extends StatefulWidget {
  const WorkerHomeScreen({super.key});

  @override
  State<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends State<WorkerHomeScreen> {
  bool available = true;

  static const jobs = [
    {
      'title': 'Restaurant Menu Design',
      'meta': 'Design · 2 km away',
      'pay': 'Rs. 4,000',
    },
    {
      'title': 'Laptop Software Installation',
      'meta': 'IT Support · Remote',
      'pay': 'Rs. 1,500',
    },
    {
      'title': 'Assignment Formatting',
      'meta': 'Writing · 5 km away',
      'pay': 'Rs. 800',
    },
  ];

  static const myWork = [
    {
      'title': 'Shop Display Banner',
      'status': 'In Progress',
      'info': 'Rs. 3,000 · due in 2 days',
      'action': 'Open Chat',
    },
    {
      'title': 'Math Homework Help',
      'status': 'Open',
      'info': 'Rs. 1,200 · 3 offers',
      'action': 'View Offers',
    },
  ];

  Widget topBar() {
    return Row(
      children: [
        const KaamLogo(size: 36),
        const Spacer(),
        Stack(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kBorder),
              ),
              child: const Icon(Icons.notifications_none,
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
        const SizedBox(width: 10),
        CircleAvatar(
          radius: 18,
          backgroundColor: kDark,
          child: Text(
            UserSession.initials,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget statCard(String value, String label) {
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
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: kDark),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget jobCard(Map<String, String> job) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  job['title']!,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                job['pay']!,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: kGreen),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  job['meta']!,
                  style: const TextStyle(fontSize: 12, color: kGrey),
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                text: 'Send Offer',
                filled: true,
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Offer sent for this job'),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget workCard(Map<String, String> task) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task['title']!,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: task['status']!),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  task['info']!,
                  style: const TextStyle(fontSize: 12, color: kGrey),
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                text: task['action']!,
                filled: task['status'] == 'Open',
                onPressed: () {
                  // Opens chat / offers later
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget profileCard() {
    final skills = UserSession.skills.isEmpty
        ? const <String>{'Design', 'Writing'}
        : UserSession.skills;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: kGreen,
                child: Text(
                  UserSession.initials,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UserSession.name.isEmpty ? 'Your name' : UserSession.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                    ),
                    Text(
                      [
                        if (UserSession.city.isNotEmpty) UserSession.city,
                        UserSession.workPreference,
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12, color: kGrey),
                    ),
                    const SizedBox(height: 2),
                    const Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'KAAM Score 78',
                            style: TextStyle(fontWeight: FontWeight.w700, color: kGreen),
                          ),
                          TextSpan(
                            text: ' · 12 tasks done',
                            style: TextStyle(color: kGrey),
                          ),
                        ],
                      ),
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (UserSession.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              UserSession.bio,
              style: const TextStyle(fontSize: 12, color: kGrey, height: 1.4),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'My Skills',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: skills
                .map((s) => SelectChip(label: s, selected: true, onTap: () {}))
                .toList(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                topBar(),
                const SizedBox(height: 20),
                Text(
                  'Hello, ${UserSession.firstName} 👋',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Ready to pick up some work today?',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_outlined, size: 18, color: kGreen),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Available for work',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500, color: kDark),
                        ),
                      ),
                      Switch(
                        value: available,
                        activeThumbColor: kGreen,
                        onChanged: (v) => setState(() => available = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    statCard('3', 'Active Jobs'),
                    const SizedBox(width: 10),
                    statCard('12', 'Completed'),
                    const SizedBox(width: 10),
                    statCard('24.5k', 'Earned'),
                  ],
                ),
                const SizedBox(height: 24),
                const SectionHeader(title: 'Available Jobs'),
                const SizedBox(height: 12),
                ...jobs.map(jobCard),
                const SizedBox(height: 12),
                const SectionHeader(title: 'My Work'),
                const SizedBox(height: 12),
                ...myWork.map(workCard),
                const SizedBox(height: 12),
                const SectionHeader(title: 'My Profile'),
                const SizedBox(height: 12),
                profileCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
