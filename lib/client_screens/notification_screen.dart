import 'package:flutter/material.dart';
import 'package:kaam/client_screens/task_offers_screen.dart';

import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'leave_review_screen.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  // Sample data. This will come from Firebase later.
  static const items = <Map<String, String>>[
    {
      'type': 'offer',
      'title': 'New offer on "Restaurant Menu Design"',
      'time': '2 min ago',
      'target': 'Restaurant Menu Design',
      'offers': '4',
    },
    {
      'type': 'message',
      'title': 'Sara Malik sent you a message',
      'time': '1 hour ago',
      'target': 'Sara Malik',
    },
    {
      'type': 'completed',
      'title': '"Assignment Formatting" was marked completed',
      'time': 'Yesterday',
      'target': 'Assignment Formatting',
      'worker': 'Hamza Raza',
    },
    {
      'type': 'offer',
      'title': '2 new offers on "Math Tutoring Sessions"',
      'time': '2 days ago',
      'target': 'Math Tutoring Sessions',
      'offers': '2',
    },
  ];

  IconData iconFor(String type) {
    switch (type) {
      case 'message':
        return Icons.chat_bubble_outline;
      case 'completed':
        return Icons.check_circle_outline;
      default:
        return Icons.local_offer_outlined;
    }
  }

  void open(BuildContext context, Map<String, String> item) {
    Widget screen;
    switch (item['type']) {
      case 'message':
        screen = ChatScreen(name: item['target']!);
        break;
      case 'completed':
        screen = LeaveReviewScreen(
          taskTitle: item['target']!,
          workerName: item['worker']!,
        );
        break;
      default:
        screen = TaskOffersScreen(
          taskTitle: item['target']!,
          offerCount: int.parse(item['offers'] ?? '0'),
        );
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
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
            child: Column(
              children: items.map((item) {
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
                            child: Icon(iconFor(item['type']!),
                                size: 20, color: kGreen),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['title']!,
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: kDark),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item['time']!,
                                  style: TextStyle(
                                      fontSize: 11, color: kGrey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}