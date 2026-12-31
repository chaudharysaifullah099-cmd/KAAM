import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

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
  final _picker = ImagePicker();

  bool _sending = false;
  bool _uploadingImage = false;
  String? _chatId;
  String? _error;
  String _lastMarkedReadSignature = '';

  StreamSubscription<Map<String, dynamic>>? _metaSub;
  Timer? _typingTimer;
  Timer? _typingExpiryTimer;
  bool _isSelfTyping = false;
  int _otherLastReadAt = 0;
  bool _otherIsTyping = false;

  String get chatKey => '${widget.name}|${widget.subtitle}';
  List<Map<String, String>> get localMessages => appState.chat(chatKey);

  @override
  void initState() {
    super.initState();
    controller.addListener(_onTextChanged);
    _resolveChat();
  }

  void _onTextChanged() {
    final chatId = _chatId;
    if (chatId == null || chatId.isEmpty) return;
    final hasText = controller.text.trim().isNotEmpty;
    if (hasText && !_isSelfTyping) {
      _isSelfTyping = true;
      DatabaseService.instance.setChatTyping(chatId, true);
    }
    _typingTimer?.cancel();
    if (hasText) {
      _typingTimer = Timer(const Duration(seconds: 3), () {
        _clearTyping();
      });
    } else if (_isSelfTyping) {
      _clearTyping();
    }
  }

  void _clearTyping() {
    _typingTimer?.cancel();
    if (!_isSelfTyping) return;
    _isSelfTyping = false;
    final chatId = _chatId;
    if (chatId != null && chatId.isNotEmpty) {
      DatabaseService.instance.setChatTyping(chatId, false);
    }
  }

  Future<void> _resolveChat() async {
    final other = widget.otherUserId.trim();
    if (other.isEmpty) return;
    try {
      final id = await DatabaseService.instance.resolveChatIdForParticipant(other);
      if (!mounted) return;
      setState(() {
        _chatId = id;
        _error = null;
      });
      if (id != null) {
        _listenChatMeta(id);
        await DatabaseService.instance.markChatRead(id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load chat: $e');
    }
  }

  void _listenChatMeta(String chatId) {
    _metaSub?.cancel();
    final other = widget.otherUserId.trim();
    _metaSub = DatabaseService.instance.watchChatMeta(chatId).listen((meta) {
      if (!mounted) return;
      final lastReadBy = (meta['lastReadBy'] is Map)
          ? Map<String, dynamic>.from(meta['lastReadBy'])
          : const <String, dynamic>{};
      final typingBy = (meta['typingBy'] is Map)
          ? Map<String, dynamic>.from(meta['typingBy'])
          : const <String, dynamic>{};

      final otherReadRaw = lastReadBy[other];
      final otherReadAt = otherReadRaw is num ? otherReadRaw.toInt() : 0;

      final otherTypingRaw = typingBy[other];
      final otherTypingAt = otherTypingRaw is num ? otherTypingRaw.toInt() : 0;
      final ageMs = DateTime.now().millisecondsSinceEpoch - otherTypingAt;
      final typingNow = otherTypingAt > 0 && ageMs < 6000;

      _typingExpiryTimer?.cancel();
      if (typingNow) {
        _typingExpiryTimer = Timer(Duration(milliseconds: math.max(500, 6000 - ageMs)), () {
          if (mounted && _otherIsTyping) {
            setState(() => _otherIsTyping = false);
          }
        });
      }

      if (otherReadAt != _otherLastReadAt || typingNow != _otherIsTyping) {
        setState(() {
          _otherLastReadAt = otherReadAt;
          _otherIsTyping = typingNow;
        });
      }
    });
  }

  @override
  void dispose() {
    _clearTyping();
    _typingTimer?.cancel();
    _typingExpiryTimer?.cancel();
    _metaSub?.cancel();
    controller.removeListener(_onTextChanged);
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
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
    _clearTyping();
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
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Send failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    if (_uploadingImage || _sending) return;
    final other = widget.otherUserId.trim();
    if (other.isEmpty) {
      showAppToast(context, 'Image sharing requires an active conversation.');
      return;
    }
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (picked == null || !mounted) return;
      final chatId = _chatId ?? await DatabaseService.instance.resolveChatIdForParticipant(other);
      if (chatId == null || chatId.isEmpty) {
        if (mounted) showAppToast(context, 'Could not initialize chat for image upload.');
        return;
      }
      if (_chatId == null && mounted) {
        setState(() => _chatId = chatId);
        _listenChatMeta(chatId);
      }

      setState(() => _uploadingImage = true);
      final bytes = await picked.readAsBytes();
      final nameParts = picked.name.split('.');
      final ext = nameParts.length > 1 ? nameParts.last.toLowerCase() : 'jpg';
      final contentType = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };

      final url = await DatabaseService.instance.uploadChatImage(
        chatId: chatId,
        bytes: bytes,
        fileExtension: ext,
        contentType: contentType,
      );
      if (url == null || url.isEmpty) {
        if (mounted) showAppToast(context, 'Could not upload image.');
        return;
      }

      await DatabaseService.instance.addChatImageMessage(
        chatKey: chatKey,
        imageUrl: url,
        participantIds: [other],
        caption: controller.text.trim(),
      );
      controller.clear();
      _clearTyping();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image upload failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: kGreen),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: kGreen),
              title: const Text('Take a Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openFullImage(String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Could not load image', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget bubbleFromMap({
    required bool mine,
    required String text,
    required String imageUrl,
    required String timeLabel,
    required bool isRead,
    required double maxWidth,
  }) {
    final hasImage = imageUrl.trim().isNotEmpty;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: hasImage
            ? const EdgeInsets.all(6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxWidth),
        decoration: BoxDecoration(
          color: mine ? kGreen : kCard,
          borderRadius: BorderRadius.circular(14),
          border: mine ? null : Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasImage)
              GestureDetector(
                onTap: () => _openFullImage(imageUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    imageUrl,
                    width: math.min(maxWidth - 12, 240),
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return SizedBox(
                        width: 200,
                        height: 150,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: mine ? Colors.white : kGreen,
                            strokeWidth: 2,
                          ),
                        ),
                      );
                    },
                    errorBuilder: (_, _, _) => Container(
                      width: 200,
                      height: 100,
                      color: Colors.black12,
                      alignment: Alignment.center,
                      child: Icon(Icons.broken_image_outlined, color: mine ? Colors.white70 : kGrey),
                    ),
                  ),
                ),
              ),
            if (text.isNotEmpty) ...[
              if (hasImage) const SizedBox(height: 6),
              Padding(
                padding: hasImage ? const EdgeInsets.symmetric(horizontal: 6) : EdgeInsets.zero,
                child: Text(
                  text,
                  style: TextStyle(fontSize: 13, color: mine ? Colors.white : kDark),
                ),
              ),
            ],
            if (timeLabel.isNotEmpty || mine) ...[
              const SizedBox(height: 4),
              Padding(
                padding: hasImage ? const EdgeInsets.symmetric(horizontal: 6) : EdgeInsets.zero,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (timeLabel.isNotEmpty)
                      Text(
                        timeLabel,
                        style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : kGrey),
                      ),
                    if (mine) ...[
                      if (timeLabel.isNotEmpty) const SizedBox(width: 4),
                      Icon(
                        isRead ? Icons.done_all : Icons.done,
                        size: 14,
                        color: isRead ? const Color(0xFFB3E5FC) : Colors.white70,
                      ),
                    ],
                  ],
                ),
              ),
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
      itemBuilder: (context, i) => bubbleFromMap(
        mine: messages[i]['from'] == 'me',
        text: messages[i]['text'] ?? '',
        imageUrl: messages[i]['imageUrl'] ?? '',
        timeLabel: '',
        isRead: false,
        maxWidth: maxBubble,
      ),
    );
  }

  Widget _buildFirestoreMessages(double maxBubble) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: TextStyle(color: kGrey)),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _resolveChat, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_chatId == null) return const Center(child: CircularProgressIndicator());
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseService.instance.watchChatMessages(_chatId!, limit: 100),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load messages: ${snap.error}', style: TextStyle(color: kGrey)),
            ),
          );
        }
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
            final createdRaw = m['createdAt'];
            final createdMs = createdRaw is num ? createdRaw.toInt() : 0;
            final isRead = m['from'] == 'me' && createdMs > 0 && _otherLastReadAt >= createdMs;
            return bubbleFromMap(
              mine: m['from'] == 'me',
              text: (m['text'] ?? '').toString(),
              imageUrl: (m['imageUrl'] ?? '').toString(),
              timeLabel: _formatTime(createdRaw),
              isRead: isRead,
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
                  Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                  ),
                  if (_otherIsTyping)
                    const Text(
                      'Typing...',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kGreen),
                    )
                  else if (widget.subtitle.isNotEmpty)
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
                Expanded(child: useFirestore ? _buildFirestoreMessages(maxBubble) : _buildLocalMessages(maxBubble)),
                if (_otherIsTyping)
                  Padding(
                    padding: const EdgeInsets.only(left: 16, bottom: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${widget.name} is typing...',
                        style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: kGreen),
                      ),
                    ),
                  ),
                if (_uploadingImage)
                  const LinearProgressIndicator(color: kGreen, minHeight: 2),
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 12, 12),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: kBorder))),
                  child: Row(
                    children: [
                      if (useFirestore)
                        IconButton(
                          tooltip: 'Send photo',
                          onPressed: (_uploadingImage || _sending) ? null : _showImageSourceSheet,
                          icon: Icon(Icons.image_outlined, color: _uploadingImage ? kGrey : kGreen),
                        ),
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
                        onTap: (_sending || _uploadingImage) ? null : send,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: (_sending || _uploadingImage) ? kGrey : kGreen, shape: BoxShape.circle),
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
