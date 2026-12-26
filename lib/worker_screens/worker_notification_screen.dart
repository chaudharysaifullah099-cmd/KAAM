import 'package:flutter/material.dart';

import '../client_screens/chat_screen.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'my_job_screen.dart';
import 'task_detail_screen.dart';
import 'worker_sample_data.dart';

class WorkerNotificationsScreen extends StatelessWidget {
  const WorkerNotificationsScreen({super.key});

  // Sample data. This will come from Firebase later.
  static const sampleItems = <Map<String, String>>[
    {
      'type': 'accepted',
      'title': 'Your offer for "Logo Redesign for Bakery" was accepted',
      'time': '10 min ago',
    },
    {
      'type': 'task',
      'title': 'New task near you: "Install Windows on 3 PCs"',
      'time': '1 hour ago',
      'target': 'Install Windows on 3 PCs',
    },
    {
      'type': 'message',
      'title': 'Ayesha Khan sent you a message',
      'time': '3 hours ago',
      'target': 'Ayesha Khan',
    },
    {
      'type': 'payment',
      'title': 'Payment of Rs. 2,000 received',
      'time': 'Yesterday',
    },
  ];

  List<Map<String, String>> get items => [
        ...appState.workerNotifications,
        ...sampleItems,
      ];

  IconData iconFor(String type) {
    switch (type) {
      case 'task':
        return Icons.location_on_outlined;
      case 'message':
        return Icons.chat_bubble_outline;
      case 'payment':
        return Icons.payments_outlined;
      default:
        return Icons.check_circle_outline;
    }
  }

  void open(BuildContext context, Map<String, String> item) {
    Widget screen;
    switch (item['type']) {
      case 'task':
        final task = openTasks.firstWhere(
          (t) => t['title'] == item['target'],
          orElse: () => openTasks.first,
        );
        screen = TaskDetailsScreen(task: task);
        break;
      case 'message':
        screen = ChatScreen(
          name: item['target'] ?? 'Client',
          otherUserId: item['senderId'] ?? item['otherUserId'] ?? item['userId'] ?? '',
        );
        break;
      case 'payment':
        screen = const EarningsScreen();
        break;
      default:
        screen = const MyJobsScreen(initialFilter: 'In Progress');
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Widget notificationCard(BuildContext context, Map<String, String> item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => open(context, item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: kLightGreen,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(iconFor(item['type'] ?? ''), size: 20, color: kGreen),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title'] ?? '',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: kDark),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item['time'] ?? '',
                      style: TextStyle(fontSize: 11, color: kGrey),
                    ),
                  ],
                ),
              ),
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
      backgroundColor: kSurface,
      appBar: kaamAppBar('Notifications'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: AnimatedBuilder(
              animation: appState,
              builder: (context, _) => Column(
                children:
                    items.map((item) => notificationCard(context, item)).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
