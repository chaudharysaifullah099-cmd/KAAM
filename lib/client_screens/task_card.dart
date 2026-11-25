import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'leave_review_screen.dart';
import 'task_offers_screen.dart';

// Opens the right screen for the button on a task card.
void openTaskAction(BuildContext context, Map<String, String> task) {
  final title = task['title'] ?? '';
  final worker = task['worker'] ?? 'Worker';

  Widget screen;
  switch (task['action']) {
    case 'Open Chat':
      screen = ChatScreen(name: worker, subtitle: title);
      break;
    case 'Leave Review':
      screen = LeaveReviewScreen(taskTitle: title, workerName: worker);
      break;
    default:
      final match = RegExp(r'(\d+) offer').firstMatch(task['info'] ?? '');
      final offerCount = match == null ? 0 : int.parse(match.group(1)!);
      screen = TaskOffersScreen(taskTitle: title, offerCount: offerCount);
  }

  Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
}

class TaskCard extends StatelessWidget {
  final Map<String, String> task;

  const TaskCard({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final status = task['status']!;
    final reviewed = task['action'] == 'Reviewed';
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
                  style: TextStyle(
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
                  style: TextStyle(fontSize: 12, color: kGrey),
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                text: reviewed ? 'Reviewed' : task['action']!,
                filled: status == 'Open' && !reviewed,
                onPressed: reviewed ? null : () => openTaskAction(context, task),
              ),
            ],
          ),
        ],
      ),
    );
  }
}