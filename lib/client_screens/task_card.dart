import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'leave_review_screen.dart';
import 'post_task_screen.dart';
import 'sample_data.dart';
import 'task_offers_screen.dart';

void openTaskAction(BuildContext context, Map<String, String> task) {
  final title = task['title'] ?? '';
  final worker = task['worker'] ?? 'Worker';
  final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';

  Widget screen;
  switch (task['action']) {
    case 'Open Chat':
      screen = ChatScreen(
        name: worker,
        subtitle: title,
        otherUserId: task['workerId'] ?? task['acceptedWorkerId'] ?? '',
      );
      break;
    case 'Leave Review':
      screen = LeaveReviewScreen(
        taskTitle: title,
        workerName: worker,
        workerId: task['workerId'] ?? '',
        taskId: taskId,
        jobId: task['jobId'] ?? (taskId.isNotEmpty ? 'job_$taskId' : ''),
      );
      break;
    default:
      final match = RegExp(r'(\d+) offer').firstMatch(task['info'] ?? '');
      final offerCount = match == null ? 0 : int.parse(match.group(1)!);
      screen = TaskOffersScreen(taskTitle: title, taskId: taskId, offerCount: offerCount);
  }

  Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
}

class TaskCard extends StatelessWidget {
  final Map<String, String> task;

  const TaskCard({super.key, required this.task});

  Future<void> _edit(BuildContext context) async {
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => PostTaskScreen(initialTask: task)),
    );
    if (result == null) return;
    final title = task['title'] ?? '';
    final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';
    final changes = <String, String>{
      'title': result['title'] ?? title,
      'category': result['category'] ?? task['category'] ?? '',
      'description': result['description'] ?? task['description'] ?? '',
      'budget': result['budget'] ?? task['budget'] ?? '',
      'location': result['location'] ?? task['location'] ?? '',
      'deadline': result['deadline'] ?? task['deadline'] ?? '',
      'workType': result['workType'] ?? task['workType'] ?? '',
      'info': 'Rs. ${result['budget'] ?? ''} - updated',
    };
    if (taskId.isNotEmpty) {
      DatabaseService.instance.updateTaskById(taskId, changes);
    } else {
      DatabaseService.instance.updateTask(title, changes);
    }
    final idx = myTasks.indexWhere((t) =>
        (taskId.isNotEmpty && (t['docId'] == taskId || t['taskId'] == taskId)) ||
        t['title'] == title);
    if (idx != -1) {
      final updated = Map<String, String>.from(myTasks[idx]);
      updated.addAll(changes);
      myTasks[idx] = updated;
    }
    appState.markChanged();
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('Delete "${task['title'] ?? 'this task'}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    final title = task['title'] ?? '';
    final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';
    myTasks.removeWhere((t) =>
        (taskId.isNotEmpty && (t['docId'] == taskId || t['taskId'] == taskId)) ||
        t['title'] == title);
    if (taskId.isNotEmpty) {
      await DatabaseService.instance.deleteTaskById(taskId);
    } else {
      await DatabaseService.instance.deleteTask(title);
    }
    appState.markChanged();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final status = task['status'] ?? 'Open';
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
                  task['title'] ?? '',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: status),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'edit') _edit(context);
                  if (v == 'delete') _delete(context);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
                icon: Icon(Icons.more_vert, size: 18, color: kGrey),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  task['info'] ?? '',
                  style: TextStyle(fontSize: 12, color: kGrey),
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                text: reviewed ? 'Reviewed' : (task['action'] ?? 'View'),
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
