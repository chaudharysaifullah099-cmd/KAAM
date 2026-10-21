import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../widgets/widgets.dart';
import 'post_task_sheet.dart';

class ClientHomeScreen extends StatefulWidget {
  const ClientHomeScreen({super.key});

  @override
  State<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

class _ClientHomeScreenState extends State<ClientHomeScreen> {
  // Sample data. This will come from Firebase later.
  static const userName = 'Abdullah';
  static const userInitials = 'AB';

  static const categories = ['Design', 'IT Support', 'Writing', 'Tutoring'];

  static const sampleTasks = [
    {
      'title': 'Restaurant Menu Design',
      'status': 'Open',
      'info': 'Rs. 4,000 · 4 offers',
      'action': 'View Offers',
    },
    {
      'title': 'Laptop Software Installation',
      'status': 'In Progress',
      'info': 'Rs. 1,500',
      'action': 'Open Chat',
    },
    {
      'title': 'Assignment Formatting',
      'status': 'Completed',
      'info': 'Rs. 800',
      'action': 'Leave Review',
    },
  ];

  late final List<Map<String, String>> tasks =
      List<Map<String, String>>.from(sampleTasks);

  static const workers = [
    {
      'initials': 'AA',
      'name': 'Ali Ahmed',
      'role': 'Graphic Designer',
      'score': '92',
      'tasks': '48',
    },
    {
      'initials': 'SM',
      'name': 'Sara Malik',
      'role': 'IT Support',
      'score': '89',
      'tasks': '31',
    },
  ];

  String get greetingName =>
      UserSession.name.isEmpty ? userName : UserSession.firstName;

  String get avatarInitials =>
      UserSession.name.isEmpty ? userInitials : UserSession.initials;

  Future<void> openPostTaskSheet() async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const PostTaskSheet(),
    );

    if (!mounted || result == null) return;

    final budget = (result['budget'] ?? '').trim();
    final info = budget.isEmpty ? 'Just posted' : 'Rs. $budget · no offers';

    setState(() {
      tasks.insert(
        0,
        {
          'title': result['title'] ?? 'Untitled task',
          'status': 'Open',
          'info': info,
          'action': 'View Offers',
        },
      );
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Task "${result['title']}" posted')),
    );
  }

  void showPlaceholder(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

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
            avatarInitials,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget searchField() {
    return TextField(
      style: const TextStyle(fontSize: 13, color: kDark),
      decoration: InputDecoration(
        hintText: 'What task do you need help with?',
        hintStyle: const TextStyle(fontSize: 13, color: kGrey),
        prefixIcon: const Icon(Icons.search, size: 20, color: kGrey),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kGreen),
        ),
      ),
    );
  }

  Widget categoryChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kBorder),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12, color: kDark)),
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
                  fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget taskCard(Map<String, String> task) {
    final status = task['status']!;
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
              StatusBadge(status: status),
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
                filled: status == 'Open',
                onPressed: () =>
                    showPlaceholder('${task['action']} for "${task['title']}"'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget workerCard(Map<String, String> worker) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: kGreen,
            child: Text(
              worker['initials']!,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  worker['name']!,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
                Text(
                  worker['role']!,
                  style: const TextStyle(fontSize: 12, color: kGrey),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'KAAM Score ${worker['score']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: kGreen),
                      ),
                      TextSpan(
                        text: ' · ${worker['tasks']} tasks done',
                        style: const TextStyle(color: kGrey),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SmallButton(
            text: 'View Profile',
            onPressed: () =>
                showPlaceholder('Profile of ${worker['name']} coming soon'),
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
                  'Hello, $greetingName 👋',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 2),
                const Text(
                  'What do you need done today?',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 16),
                searchField(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: categories.map(categoryChip).toList(),
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  text: '+ Post a Task',
                  onPressed: openPostTaskSheet,
                ),
                const SizedBox(height: 8),
                const Center(
                  child: Text(
                    'Find the right person for your task',
                    style: TextStyle(fontSize: 12, color: kGrey),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    statCard('3', 'Open Tasks'),
                    const SizedBox(width: 10),
                    statCard('2', 'Active Tasks'),
                    const SizedBox(width: 10),
                    statCard('12', 'Completed'),
                  ],
                ),
                const SizedBox(height: 24),
                const SectionHeader(title: 'Recent Tasks'),
                const SizedBox(height: 12),
                ...tasks.map(taskCard),
                const SizedBox(height: 12),
                const SectionHeader(title: 'Recommended Workers'),
                const SizedBox(height: 12),
                ...workers.map(workerCard),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
