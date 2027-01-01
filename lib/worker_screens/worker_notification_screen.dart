import 'package:flutter/material.dart';

import '../client_screens/chat_screen.dart';
import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'browse_task_screen.dart';
import 'earning_screen.dart';
import 'my_job_screen.dart';
import 'verification_screen.dart';

class WorkerNotificationsScreen extends StatefulWidget {
  const WorkerNotificationsScreen({super.key});

  @override
  State<WorkerNotificationsScreen> createState() => _WorkerNotificationsScreenState();
}

class _WorkerNotificationsScreenState extends State<WorkerNotificationsScreen> {
  bool _markingAll = false;
  int _refreshTick = 0;

  IconData iconFor(String type) {
    switch (type) {
      case 'task':
        return Icons.location_on_outlined;
      case 'message':
        return Icons.chat_bubble_outline;
      case 'payment':
        return Icons.payments_outlined;
      case 'report_status':
        return Icons.flag_outlined;
      case 'dispute_status':
        return Icons.gavel_outlined;
      case 'verification':
        return Icons.verified_outlined;
      case 'accepted':
        return Icons.check_circle_outline;
      case 'job_completed':
        return Icons.task_alt_outlined;
      default:
        return Icons.notifications_none;
    }
  }

  String _timeLabel(dynamic v) {
    if (v is! int && v is! num) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch((v as num).toInt()).toLocal();
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _open(BuildContext context, Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    if (id.isNotEmpty && item['read'] != true) {
      try {
        await DatabaseService.instance.markNotificationRead(id);
      } catch (_) {}
    }
    if (!context.mounted) return;
    final type = (item['type'] ?? '').toString();
    final data = (item['data'] is Map) ? Map<String, dynamic>.from(item['data']) : <String, dynamic>{};
    switch (type) {
      case 'message':
        final otherUserId = (data['senderId'] ?? item['senderId'] ?? '').toString();
        if (otherUserId.isEmpty) {
          showAppToast(context, 'Chat unavailable for this notification.');
          return;
        }
        Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(
          name: (data['senderName'] ?? data['target'] ?? 'Chat').toString(),
          otherUserId: otherUserId,
          subtitle: (data['target'] ?? data['taskTitle'] ?? '').toString(),
        )));
        return;
      case 'payment':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const EarningsScreen()));
        return;
      case 'accepted':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MyJobsScreen(initialFilter: 'Assigned')));
        return;
      case 'job_completed':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MyJobsScreen(initialFilter: 'Completed')));
        return;
      case 'job_tracking':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MyJobsScreen(initialFilter: 'Active')));
        return;
      case 'verification':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const VerificationScreen()));
        return;
      case 'task':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const BrowseTasksScreen()));
        return;
      case 'dispute_status':
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text((item['title'] ?? 'Dispute update').toString()),
            content: Text('${(item['body'] ?? '').toString().isNotEmpty ? '${item['body']}\n\n' : ''}${_timeLabel(item['createdAt'])}'),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const MyJobsScreen()));
                },
                child: const Text('View Jobs'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          ),
        );
        return;
      default:
        await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
          title: Text((item['title'] ?? 'Notification').toString()),
          content: Text('${(item['body'] ?? '').toString().isNotEmpty ? '${item['body']}\n\n' : ''}Type: ${type.isEmpty ? 'general' : type}\n${_timeLabel(item['createdAt'])}'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ));
        return;
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await DatabaseService.instance.markAllNotificationsRead();
      if (mounted) showAppToast(context, 'All notifications marked as read.');
    } catch (e) {
      if (mounted) showAppToast(context, 'Could not mark all read: $e');
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Notifications', actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => setState(() => _refreshTick++),
          icon: const Icon(Icons.refresh),
        ),
        TextButton(
          onPressed: _markingAll ? null : _markAllRead,
          child: Text(_markingAll ? 'Marking...' : 'Mark all read'),
        ),
      ]),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          key: ValueKey(_refreshTick),
          stream: DatabaseService.instance.watchMyNotifications(limit: 100),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Could not load notifications: ${snap.error}', style: TextStyle(color: kGrey), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  TextButton(onPressed: () => setState(() => _refreshTick++), child: const Text('Retry')),
                ]),
              ));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final items = snap.data!;
            if (items.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('No notifications yet.', style: TextStyle(color: kGrey))));
            return RefreshIndicator(
              onRefresh: () async {
                setState(() => _refreshTick++);
                await Future<void>.delayed(const Duration(milliseconds: 250));
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final item = items[i];
                  final read = item['read'] == true;
                  final type = (item['type'] ?? '').toString();
                  final title = (item['title'] ?? '').toString();
                  final body = (item['body'] ?? '').toString();
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder), color: read ? kCard : kLightGreen.withValues(alpha: 0.35)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _open(context, item),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Container(width: 40, height: 40, decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(10)), child: Icon(iconFor(type), size: 20, color: kGreen)),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title.isEmpty ? 'Notification' : title, style: TextStyle(fontSize: 13, fontWeight: read ? FontWeight.w500 : FontWeight.w700, color: kDark)),
                            if (body.isNotEmpty) ...[const SizedBox(height: 2), Text(body, style: TextStyle(fontSize: 12, color: kGrey))],
                            const SizedBox(height: 2),
                            Text(_timeLabel(item['createdAt']), style: TextStyle(fontSize: 11, color: kGrey)),
                          ])),
                          if (!read) Container(width: 8, height: 8, decoration: const BoxDecoration(color: kGreen, shape: BoxShape.circle)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
