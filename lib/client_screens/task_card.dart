import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'leave_review_screen.dart';
import 'payments_screen.dart';
import 'post_task_screen.dart';
import 'sample_data.dart';
import 'task_offers_screen.dart';
import 'worker_tracking_screen.dart';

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

class TaskCard extends StatefulWidget {
  final Map<String, String> task;
  final Future<void> Function()? onChanged;

  const TaskCard({super.key, required this.task, this.onChanged});

  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard> {
  bool _busy = false;

  Map<String, String> get task => widget.task;

  Future<void> _notifyChanged() async {
    appState.markChanged();
    if (widget.onChanged != null) {
      await widget.onChanged!();
    }
  }

  Future<void> _edit(BuildContext context) async {
    if (_busy) return;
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
    setState(() => _busy = true);
    try {
      if (taskId.isNotEmpty) {
        await DatabaseService.instance.updateTaskById(taskId, changes);
      } else {
        await DatabaseService.instance.updateTask(title, changes);
      }
      final idx = myTasks.indexWhere((t) =>
          (taskId.isNotEmpty && (t['docId'] == taskId || t['taskId'] == taskId)) ||
          t['title'] == title);
      if (idx != -1) {
        final updated = Map<String, String>.from(myTasks[idx]);
        updated.addAll(changes);
        updated['status'] = 'Open';
        updated['info'] = 'Updated · waiting for offers';
        updated.remove('taskApprovalReason');
        myTasks[idx] = updated;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task updated.')));
      }
      await _notifyChanged();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(BuildContext context) async {
    if (_busy) return;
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
    setState(() => _busy = true);
    try {
      myTasks.removeWhere((t) =>
          (taskId.isNotEmpty && (t['docId'] == taskId || t['taskId'] == taskId)) ||
          t['title'] == title);
      if (taskId.isNotEmpty) {
        await DatabaseService.instance.deleteTaskById(taskId);
      } else {
        await DatabaseService.instance.deleteTask(title);
      }
      await _notifyChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rescheduleTask(BuildContext context) async {
    if (_busy) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 2)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !context.mounted) return;
    final day = picked.day.toString().padLeft(2, '0');
    final month = picked.month.toString().padLeft(2, '0');
    final formatted = '$day/$month/${picked.year}';
    final title = task['title'] ?? '';
    final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';
    final changes = <String, String>{
      'title': title,
      'category': task['category'] ?? '',
      'description': task['description'] ?? '',
      'budget': task['budget'] ?? '',
      'location': task['location'] ?? '',
      'workType': task['workType'] ?? '',
      'deadline': formatted,
      'info': 'Rescheduled · Due $formatted',
    };
    setState(() => _busy = true);
    try {
      if (taskId.isNotEmpty) {
        await DatabaseService.instance.updateTaskById(taskId, changes);
      } else {
        await DatabaseService.instance.updateTask(title, changes);
      }
      final idx = myTasks.indexWhere((t) =>
          (taskId.isNotEmpty && (t['docId'] == taskId || t['taskId'] == taskId)) ||
          t['title'] == title);
      if (idx != -1) {
        final updated = Map<String, String>.from(myTasks[idx]);
        updated['deadline'] = formatted;
        updated['info'] = 'Rescheduled · Due $formatted';
        myTasks[idx] = updated;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Task rescheduled to $formatted.')),
        );
      }
      await _notifyChanged();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reopenTask(BuildContext context) async {
    if (_busy) return;
    final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';
    if (taskId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Task ID missing.')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reopen task?'),
        content: Text('Reopen "${task['title'] ?? 'this task'}" so workers can send new offers?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reopen')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.reopenTask(taskId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (res['message'] ?? (res['ok'] == true ? 'Task reopened.' : 'Could not reopen task.')).toString(),
            ),
          ),
        );
      }
      if (res['ok'] == true) {
        final idx = myTasks.indexWhere((t) => (t['docId'] == taskId || t['taskId'] == taskId || t['id'] == taskId));
        if (idx != -1) {
          final updated = Map<String, String>.from(myTasks[idx]);
          updated['status'] = 'Open';
          updated['action'] = 'View Offers';
          updated['info'] = 'Reopened · waiting for offers';
          myTasks[idx] = updated;
        }
      }
      await _notifyChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelTask(BuildContext context) async {
    if (_busy) return;
    final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';
    if (taskId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task ID missing.')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel task?'),
        content: Text('Cancel "${task['title'] ?? 'this task'}"? Pending offers will be rejected.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel Task')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.cancelTask(taskId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Task cancelled.' : 'Could not cancel task.')).toString())));
      }
      if (res['ok'] == true) {
        final idx = myTasks.indexWhere((t) => (t['docId'] == taskId || t['taskId'] == taskId || t['id'] == taskId));
        if (idx != -1) {
          final updated = Map<String, String>.from(myTasks[idx]);
          updated['status'] = 'Cancelled';
          updated['info'] = 'Cancelled';
          myTasks[idx] = updated;
        }
      }
      await _notifyChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _raiseDispute(BuildContext context) async {
    if (_busy) return;
    final taskId = (task['docId'] ?? task['taskId'] ?? task['id'] ?? '').toString().trim();
    if (taskId.isEmpty) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task ID missing.')));
      return;
    }
    final reasonCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Raise dispute'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
          TextField(controller: detailsCtrl, decoration: const InputDecoration(labelText: 'Details (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
        ],
      ),
    );
    if (ok != true) return;
    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reason is required.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.createDispute(taskId: taskId, reason: reason, details: detailsCtrl.text.trim());
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Dispute submitted.' : 'Could not submit dispute.')).toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _resolveJobId(BuildContext context, String taskId) async {
    final direct = (task['jobId'] ?? '').toString().trim();
    if (direct.isNotEmpty) return direct;
    if (taskId.isEmpty) return null;
    final job = await DatabaseService.instance.getJobForTask(taskId);
    if (job == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No matching job found for this task yet. Please refresh.')));
      }
      return null;
    }
    if (job['__error__'] == 'duplicate') {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Multiple job records found for this task. Please contact support/admin.')));
      }
      return null;
    }
    final id = (job['jobId'] ?? job['id'] ?? '').toString().trim();
    if (id.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job record is missing an ID. Please refresh.')));
      }
      return null;
    }
    return id;
  }

  Future<void> _confirmCompletion(BuildContext context) async {
    if (_busy) return;
    final taskId = task['docId'] ?? task['taskId'] ?? task['id'] ?? '';
    setState(() => _busy = true);
    try {
      final jobId = await _resolveJobId(context, taskId);
      if (jobId == null || jobId.isEmpty) return;
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm completion?'),
          content: Text('Confirm "${task['title'] ?? 'this job'}" is completed?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
          ],
        ),
      );
      if (ok != true) return;
      final res = await DatabaseService.instance.confirmJobCompletion(jobId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Job completed.' : 'Could not confirm completion.')).toString())));
      }
      if (res['ok'] == true) {
        final idx = myTasks.indexWhere((t) => (t['docId'] == taskId || t['taskId'] == taskId || t['id'] == taskId) || (taskId.isEmpty && t['title'] == task['title']));
        if (idx != -1) {
          final updated = Map<String, String>.from(myTasks[idx]);
          updated['status'] = 'Completed';
          updated['action'] = 'Leave Review';
          myTasks[idx] = updated;
        }
      }
      await _notifyChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final status = task['status'] ?? 'Open';
    final reviewed = task['action'] == 'Reviewed';
    final statusLower = status.toLowerCase();
    final isPendingApproval = statusLower == 'pending admin approval';
    final isRejected = statusLower == 'rejected';
    final isCancelled = statusLower == 'cancelled';
    final canTrack = statusLower == 'in progress' || statusLower == 'assigned' || statusLower == 'completionrequested';
    final canPay = (task['jobId'] ?? '').trim().isNotEmpty && (canTrack || statusLower == 'completed');
    final canEdit = statusLower == 'open' || isPendingApproval || isRejected;
    final canReschedule = statusLower == 'open' || isPendingApproval;
    final canCancel = statusLower == 'open' || isPendingApproval || isRejected;
    final canReopen = isCancelled;
    final canDispute = !_busy && statusLower != 'open' && statusLower != 'completed' && !isCancelled && !isPendingApproval && !isRejected;
    final canConfirm = status == 'CompletionRequested';
    final rejectionReason = (task['taskApprovalReason'] ?? task['rejectionReason'] ?? '').toString().trim();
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  task['title'] ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
              const SizedBox(width: 8),
              if (_busy)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Flexible(
                  flex: 0,
                  child: StatusBadge(status: status),
                ),
              PopupMenuButton<String>(
                onSelected: _busy
                    ? null
                    : (v) {
                        if (v == 'edit') _edit(context);
                        if (v == 'reschedule') _rescheduleTask(context);
                        if (v == 'delete') _delete(context);
                        if (v == 'cancel') _cancelTask(context);
                        if (v == 'reopen') _reopenTask(context);
                        if (v == 'track') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => WorkerTrackingScreen(
                                taskId: task['docId'] ?? task['taskId'] ?? task['id'] ?? '',
                                taskTitle: task['title'] ?? '',
                                workerName: task['worker'] ?? 'Worker',
                                workerId: task['workerId'] ?? task['acceptedWorkerId'] ?? '',
                              ),
                            ),
                          );
                        }
                        if (v == 'pay') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PaymentsScreen(
                                initialJobId: (task['jobId'] ?? '').trim(),
                                initialTaskTitle: task['title'] ?? '',
                              ),
                            ),
                          );
                        }
                        if (v == 'dispute') _raiseDispute(context);
                      },
                itemBuilder: (_) => [
                  if (canTrack) const PopupMenuItem(value: 'track', child: Text('Track Worker')),
                  if (canPay) const PopupMenuItem(value: 'pay', child: Text('Pay / Receipt')),
                  if (canEdit) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (canReschedule) const PopupMenuItem(value: 'reschedule', child: Text('Reschedule')),
                  if (canCancel) const PopupMenuItem(value: 'cancel', child: Text('Cancel Task')),
                  if (canReopen) const PopupMenuItem(value: 'reopen', child: Text('Reopen Task')),
                  if (canDispute) const PopupMenuItem(value: 'dispute', child: Text('Raise dispute')),
                ],
                icon: Icon(Icons.more_vert, size: 18, color: _busy ? kBorder : kGrey),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isRejected && rejectionReason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFDECEC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFF2CACA))),
                child: Text('Rejection reason: $rejectionReason', style: TextStyle(fontSize: 12, color: kDark)),
              ),
            ),
          if (isPendingApproval)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(alignment: Alignment.centerLeft, child: Text('Waiting for admin review before workers can see this task.', style: TextStyle(fontSize: 12, color: kGrey))),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 120),
                child: Text(
                  task['info'] ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: kGrey),
                ),
              ),
              if (canConfirm)
                SmallButton(
                  text: 'Confirm Completion',
                  filled: true,
                  onPressed: _busy ? null : () => _confirmCompletion(context),
                )
              else if (isPendingApproval)
                Text('Pending review', style: TextStyle(fontSize: 12, color: kGrey, fontWeight: FontWeight.w600))
              else if (isRejected)
                Text('Rejected', style: TextStyle(fontSize: 12, color: const Color(0xFFD64545), fontWeight: FontWeight.w600))
              else if (isCancelled)
                SmallButton(
                  text: 'Reopen Task',
                  filled: true,
                  onPressed: _busy ? null : () => _reopenTask(context),
                )
              else
                SmallButton(
                  text: reviewed ? 'Reviewed' : (task['action'] ?? 'View'),
                  filled: status == 'Open' && !reviewed,
                  onPressed: (_busy || reviewed) ? null : () => openTaskAction(context, task),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
