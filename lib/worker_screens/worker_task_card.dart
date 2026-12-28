import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'task_detail_screen.dart';

void openTaskDetails(BuildContext context, Map<String, String> task) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => TaskDetailsScreen(task: task)),
  );
}

class CategoryBadge extends StatelessWidget {
  final String label;

  const CategoryBadge({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: kLightGreen,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
            fontSize: 11, fontWeight: FontWeight.w600, color: kGreen),
      ),
    );
  }
}

class WorkerTaskCard extends StatelessWidget {
  final Map<String, String> task;

  const WorkerTaskCard({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
              Flexible(
                flex: 0,
                child: CategoryBadge(label: task['category'] ?? ''),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  task['due'] ?? '',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: kGrey),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            task['title'] ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, color: kDark),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Rs. ${task['price'] ?? ''}',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: kDark),
                      ),
                      TextSpan(
                        text: ' • ${task['where'] ?? ''}',
                        style: TextStyle(color: kGrey),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: SmallButton(
                  text: 'View Task',
                  filled: true,
                  onPressed: () => openTaskDetails(context, task),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}