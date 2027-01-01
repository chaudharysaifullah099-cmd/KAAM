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
  final double? distanceKm;

  const WorkerTaskCard({super.key, required this.task, this.distanceKm});

  String _distLabel(double km) {
    if (km < 1) return '< 1 km';
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '~${km.round()} km';
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final category = (task['category'] ?? '').trim();
    final due = (task['due'] ?? '').trim();
    final rawPrice = (task['price'] ?? '').trim().isNotEmpty
        ? task['price']!.trim()
        : (task['budget'] ?? '').trim();
    final cleanPrice = rawPrice.replaceFirst(RegExp(r'^rs\.?\s*', caseSensitive: false), '').trim();
    final where = (task['where'] ?? '').trim().isNotEmpty
        ? task['where']!.trim()
        : ((task['location'] ?? '').trim().isNotEmpty
            ? task['location']!.trim()
            : (task['mode'] ?? task['workType'] ?? '').trim());
    final dist = distanceKm;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (category.isNotEmpty)
                Flexible(
                  flex: 0,
                  child: CategoryBadge(label: category),
                ),
              if (dist != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: kBorder),
                  ),
                  child: Text(
                    _distLabel(dist),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kDark),
                  ),
                ),
              ],
              if (category.isNotEmpty || dist != null) const SizedBox(width: 8),
              Expanded(
                child: Text(
                  due,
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
                        text: cleanPrice.isEmpty ? 'Budget TBD' : 'Rs. $cleanPrice',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: kDark),
                      ),
                      if (where.isNotEmpty)
                        TextSpan(
                          text: ' • $where',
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
