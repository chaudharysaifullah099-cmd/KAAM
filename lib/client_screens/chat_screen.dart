import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_actions.dart';

class ChatScreen extends StatefulWidget {
  final String name;
  final String subtitle;
  final String otherUserId;

  const ChatScreen({super.key, required this.name, this.subtitle = '', this.otherUserId = ''});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final controller = TextEditingController();
  final scrollController = ScrollController();
  bool _sending = false;
  String? _chatId;
  String? _error;
  String _lastMarkedReadSignature = '';

  String get chatKey => '${widget.name}|${widget.subtitle}';
  List<Map<String, String>> get localMessages => appState.chat(chatKey);

  @override
  void initState() {
    super.initState();
    _resolveChat();
  }

  Future<void> _resolveChat() async {
    final other = widget.otherUserId.trim();
    if (other.isEmpty) return;
    try {
      final id = await DatabaseService.instance.resolveChatIdForParticipant(other);
      if (!mounted) return;
      setState(() { _chatId = id; _error = null; });
      if (id != null) {
        await DatabaseService.instance.markChatRead(id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load chat: $e');
    }
  }

  @override
  void dispose() {
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (text.isEmpty || _sending) return;
    if (widget.otherUserId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chat is unavailable for this conversation (missing participant ID).')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await DatabaseService.instance.addChatMessage(
        chatKey,
        {'from': 'me', 'text': text},
        participantIds: [widget.otherUserId.trim()],
      );
      controller.clear();
      if (_chatId != null) {
        await DatabaseService.instance.markChatRead(_chatId!);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scrollController.hasClients) {
          scrollController.animateTo(
            scrollController.position.maxScrollExtent + 80,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Send failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget bubbleFromMap({required bool mine, required String text, required String timeLabel, required double maxWidth}) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxWidth),
        decoration: BoxDecoration(
          color: mine ? kGreen : kCard,
          borderRadius: BorderRadius.circular(14),
          border: mine ? null : Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: TextStyle(fontSize: 13, color: mine ? Colors.white : kDark)),
            if (timeLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(timeLabel, style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : kGrey)),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTime(dynamic v) {
    if (v is int) {
      final dt = DateTime.fromMillisecondsSinceEpoch(v).toLocal();
      final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final m = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      return '$h:$m $ampm';
    }
    if (v is num) return _formatTime(v.toInt());
    return '';
  }

  Widget _buildLocalMessages(double maxBubble) {
    final messages = localMessages;
    if (messages.isEmpty) return Center(child: Text('No messages yet. Say hello.', style: TextStyle(color: kGrey)));
    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: messages.length,
      itemBuilder: (context, i) => bubbleFromMap(mine: messages[i]['from'] == 'me', text: messages[i]['text'] ?? '', timeLabel: '', maxWidth: maxBubble),
    );
  }

  Widget _buildFirestoreMessages(double maxBubble) {
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error!, style: TextStyle(color: kGrey)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _resolveChat, child: const Text('Retry')),
      ])));
    }
    if (_chatId == null) return const Center(child: CircularProgressIndicator());
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseService.instance.watchChatMessages(_chatId!, limit: 100),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load messages: ${snap.error}', style: TextStyle(color: kGrey))));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final messages = snap.data!;
        if (messages.isEmpty) return Center(child: Text('No messages yet. Say hello.', style: TextStyle(color: kGrey)));

        // Mark as read when viewing incoming messages (recipient only; deduped).
        final lastIncoming = messages.lastWhere(
          (m) => m['from'] != 'me',
          orElse: () => const <String, dynamic>{},
        );
        final lastIncomingId = (lastIncoming['id'] ?? '').toString();
        if (lastIncomingId.isNotEmpty && _chatId != null) {
          final sig = '$_chatId|$lastIncomingId|${messages.length}';
          if (sig != _lastMarkedReadSignature) {
            _lastMarkedReadSignature = sig;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _chatId != null) {
                DatabaseService.instance.markChatRead(_chatId!).catchError((_) {});
              }
            });
          }
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (scrollController.hasClients) {
            final pos = scrollController.position;
            final nearBottom = (pos.maxScrollExtent - pos.pixels) < 120;
            if (nearBottom || messages.length <= 2) {
              scrollController.jumpTo(pos.maxScrollExtent);
            }
          }
        });
        return ListView.builder(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          itemCount: messages.length,
          itemBuilder: (context, i) {
            final m = messages[i];
            return bubbleFromMap(
              mine: m['from'] == 'me',
              text: (m['text'] ?? '').toString(),
              timeLabel: _formatTime(m['createdAt']),
              maxWidth: maxBubble,
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final maxBubble = math.min(MediaQuery.of(context).size.width * 0.75, 420.0);
    final useFirestore = widget.otherUserId.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(
        widget.name,
        actions: [
          if (widget.otherUserId.trim().isNotEmpty)
            PopupMenuButton<String>(
              onSelected: (v) async {
                final workerMap = <String, String>{
                  'id': widget.otherUserId.trim(),
                  'workerId': widget.otherUserId.trim(),
                  'name': widget.name,
                  'role': widget.subtitle.isEmpty ? 'User' : widget.subtitle,
                  'initials': initialsOf(widget.name),
                };
                if (v == 'report') {
                  await showReportUserDialog(
                    context,
                    targetId: widget.otherUserId.trim(),
                    targetName: widget.name,
                  );
                } else if (v == 'block') {
                  await toggleBlockWorker(context, workerMap);
                }
              },
              itemBuilder: (_) {
                final blocked = appState.blockedWorkerKeys.contains(widget.otherUserId.trim());
                return [
                  const PopupMenuItem(value: 'report', child: Text('Report user')),
                  PopupMenuItem(
                    value: 'block',
                    child: Text(
                      blocked ? 'Unblock user' : 'Block user',
                      style: TextStyle(color: blocked ? kGreen : const Color(0xFFD64545)),
                    ),
                  ),
                ];
              },
            ),
        ],
        titleWidget: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: kGreen,
              child: Text(
                initialsOf(widget.name),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark)),
                  if (widget.subtitle.isNotEmpty)
                    Text(widget.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: kGrey)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Expanded(child: useFirestore ? _buildFirestoreMessages(maxBubble) : _buildLocalMessages(maxBubble)),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: kBorder))),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          onSubmitted: (_) => send(),
                          style: TextStyle(fontSize: 13, color: kDark),
                          decoration: InputDecoration(
                            hintText: 'Type a message',
                            hintStyle: TextStyle(fontSize: 13, color: kGrey),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: kBorder)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: kGreen)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _sending ? null : send,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: _sending ? kGrey : kGreen, shape: BoxShape.circle),
                          child: _sending
                              ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.send, size: 18, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
