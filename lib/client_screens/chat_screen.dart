import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';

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

  // 'me' is the signed in user, 'them' is the other person. Shared so a
  // conversation is still there when the screen is opened again.
  String get chatKey => '$widget.name|${widget.subtitle}';

  List<Map<String, String>> get messages => appState.chat(chatKey);

  @override
  void dispose() {
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void send() {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    if (widget.otherUserId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chat is unavailable for this conversation (missing participant ID).')),
      );
      return;
    }

    final message = <String, String>{'from': 'me', 'text': text};
    setState(() => messages.add(message));
    DatabaseService.instance.addChatMessage(
      chatKey,
      message,
      participantIds: [widget.otherUserId.trim()],
    );
    appState.markChanged();
    controller.clear();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget bubble(Map<String, String> message, double maxWidth) {
    final mine = message['from'] == 'me';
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
        child: Text(
          message['text']!,
          style: TextStyle(
            fontSize: 13,
            color: mine ? Colors.white : kDark,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final maxBubble = math.min(MediaQuery.of(context).size.width * 0.75, 420.0);

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(
        widget.name,
        titleWidget: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: kGreen,
              child: Text(
                initialsOf(widget.name),
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.name,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: kDark),
                  ),
                  if (widget.subtitle.isNotEmpty)
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: kGrey),
                    ),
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
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (context, i) => bubble(messages[i], maxBubble),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: kBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          onSubmitted: (_) => send(),
                          style: TextStyle(fontSize: 13, color: kDark),
                          decoration: InputDecoration(
                            hintText: 'Type a message',
                            hintStyle:
                            TextStyle(fontSize: 13, color: kGrey),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide(color: kBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(color: kGreen),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: send,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: kGreen,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.send,
                              size: 18, color: Colors.white),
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