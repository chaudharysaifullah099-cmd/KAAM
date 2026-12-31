import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'sample_data.dart';

class MessagesScreen extends StatelessWidget {
  final bool clientMode;
  const MessagesScreen({super.key, this.clientMode = true});

  String _formatTime(dynamic v) {
    if (v is int) {
      final dt = DateTime.fromMillisecondsSinceEpoch(v).toLocal();
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
        final m = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'PM' : 'AM';
        return '$h:$m $ampm';
      }
      return '${dt.day}/${dt.month}/${dt.year}';
    }
    if (v is num) return _formatTime(v.toInt());
    return '';
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Messages'),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: DatabaseService.instance.watchMyConversations(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Could not load conversations.', style: TextStyle(color: kGrey)),
                      const SizedBox(height: 8),
                      Text('${snap.error}', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: kGrey)),
                    ],
                  ),
                ),
              );
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final items = snap.data!;
            if (items.isEmpty) {
              return Center(child: Text('No conversations yet.', style: TextStyle(color: kGrey)));
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final c = items[i];
                final otherUserId = (c['otherUserId'] ?? '').toString();
                final last = (c['lastMessage'] ?? '').toString();
                final unread = (c['unreadCount'] is num) ? (c['unreadCount'] as num).toInt() : 0;
                final time = _formatTime(c['updatedAt']);
                final name = otherUserId.isEmpty
                    ? 'Conversation'
                    : 'User ${otherUserId.length > 6 ? otherUserId.substring(0, 6) : otherUserId}';
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: otherUserId.isEmpty
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                name: name,
                                subtitle: '',
                                otherUserId: otherUserId,
                              ),
                            ),
                          );
                        },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                      color: unread > 0 ? kLightGreen : kCard,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: kGreen,
                          child: Text(
                            initialsOf(name),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 14, fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600, color: kDark),
                                    ),
                                  ),
                                  if (time.isNotEmpty)
                                    Text(time, style: TextStyle(fontSize: 11, color: kGrey)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      last.isEmpty
                                          ? 'No messages yet'
                                          : (last == 'Photo' ? '📷 Photo' : last),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12, color: unread > 0 ? kDark : kGrey),
                                    ),
                                  ),
                                  if (unread > 0)
                                    Container(
                                      margin: const EdgeInsets.only(left: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: kGreen, borderRadius: BorderRadius.circular(999)),
                                      child: Text(
                                        unread > 99 ? '99+' : '$unread',
                                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
