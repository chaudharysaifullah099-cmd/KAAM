import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'sample_data.dart';

class WorkerTrackingScreen extends StatelessWidget {
  final String taskId;
  final String taskTitle;
  final String workerName;
  final String workerId;

  const WorkerTrackingScreen({
    super.key,
    required this.taskId,
    required this.taskTitle,
    this.workerName = 'Worker',
    this.workerId = '',
  });

  static const _steps = [
    ('Accepted', 'Offer Accepted', 'Worker assigned to your task', Icons.handshake_outlined),
    ('On the Way', 'On the Way', 'Worker is heading to your location', Icons.directions_run_outlined),
    ('Arrived', 'Arrived', 'Worker has arrived at the location', Icons.location_on_outlined),
    ('Working', 'Working', 'Task is actively in progress', Icons.build_outlined),
    ('Completed', 'Completed', 'Job marked complete', Icons.check_circle_outline),
  ];

  int _currentStepIndex(String jobStatus, String trackingStatus) {
    final s = jobStatus.trim().toLowerCase();
    if (s == 'completed') return 4;
    final t = trackingStatus.trim().toLowerCase();
    if (t == 'working') return 3;
    if (t == 'arrived') return 2;
    if (t == 'on the way') return 1;
    return 0;
  }

  String _formatTimestamp(dynamic v) {
    if (v is! num || v <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(v.toInt()).toLocal();
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day}/${dt.month} · $h:$m $ampm';
  }

  Map<String, Map<String, dynamic>> _latestByStage(List<Map<String, dynamic>> history) {
    final map = <String, Map<String, dynamic>>{};
    for (final entry in history) {
      final stage = (entry['stage'] ?? '').toString().trim().toLowerCase();
      if (stage.isNotEmpty) map[stage] = entry;
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Track Worker'),
      body: SafeArea(
        child: StreamBuilder<Map<String, dynamic>?>(
          stream: DatabaseService.instance.watchJobForTask(taskId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final job = snap.data;
            final resolvedWorkerName = (job?['workerName'] ?? workerName).toString().trim().isNotEmpty
                ? (job?['workerName'] ?? workerName).toString()
                : 'Worker';
            final resolvedWorkerId = (job?['workerId'] ?? workerId).toString().trim();
            final resolvedTitle = (job?['taskTitle'] ?? taskTitle).toString().trim().isNotEmpty
                ? (job?['taskTitle'] ?? taskTitle).toString()
                : taskTitle;
            final amount = (job?['amount'] ?? '').toString();
            final jobStatus = (job?['status'] ?? 'In Progress').toString();
            final trackingStatus = (job?['trackingStatus'] ?? '').toString();
            final trackingNote = (job?['trackingNote'] ?? '').toString().trim();
            final etaRaw = job?['etaMinutes'];
            final etaMinutes = etaRaw is num ? etaRaw.toInt() : null;
            final historyRaw = job?['trackingHistory'];
            final history = historyRaw is List
                ? historyRaw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
                : const <Map<String, dynamic>>[];
            final byStage = _latestByStage(history);
            final currentIdx = _currentStepIndex(jobStatus, trackingStatus);
            final displayStage = trackingStatus.isNotEmpty ? trackingStatus : jobStatus;
            final completionNote = (job?['completionNote'] ?? '').toString().trim();
            final proofRaw = job?['completionProofUrls'];
            final proofUrls = proofRaw is List
                ? proofRaw.map((e) => e.toString().trim()).where((u) => u.startsWith('https://')).toList()
                : const <String>[];

            return SingleChildScrollView(
              child: ResponsiveWrapper(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Worker summary card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kBorder),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: kGreen,
                            child: Text(
                              initialsOf(resolvedWorkerName),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  resolvedWorkerName,
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark),
                                ),
                                Text(
                                  resolvedTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: kGrey),
                                ),
                                if (amount.isNotEmpty)
                                  Text(
                                    amount,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kGreen),
                                  ),
                              ],
                            ),
                          ),
                          SmallButton(
                            text: 'Chat',
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChatScreen(
                                  name: resolvedWorkerName,
                                  subtitle: resolvedTitle,
                                  otherUserId: resolvedWorkerId,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Live status banner
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: kLightGreen,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kGreen.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.circle, size: 8, color: kGreen),
                              const SizedBox(width: 6),
                              Text(
                                'Current Status: $displayStage',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kGreen),
                              ),
                            ],
                          ),
                          if (etaMinutes != null && currentIdx == 1) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Estimated arrival: ~$etaMinutes minutes',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark),
                            ),
                          ],
                          if (trackingNote.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Latest note: "$trackingNote"',
                              style: TextStyle(fontSize: 12, color: kDark),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Live Progress',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark),
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(_steps.length, (i) {
                      final (key, label, desc, icon) = _steps[i];
                      final done = i <= currentIdx;
                      final isCurrent = i == currentIdx;
                      final isLast = i == _steps.length - 1;
                      final stageEntry = byStage[key.toLowerCase()];
                      final timeText = stageEntry != null
                          ? _formatTimestamp(stageEntry['at'])
                          : (i == 0 ? _formatTimestamp(job?['createdAt']) : '');
                      final noteText = (stageEntry?['note'] ?? '').toString().trim();

                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: done ? kGreen : kCard,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: done ? kGreen : kBorder,
                                      width: isCurrent ? 2.5 : 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 16,
                                    color: done ? Colors.white : kGrey,
                                  ),
                                ),
                                if (!isLast)
                                  Expanded(
                                    child: Container(
                                      width: 2,
                                      margin: const EdgeInsets.symmetric(vertical: 4),
                                      color: i < currentIdx ? kGreen : kBorder,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            label,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                                              color: done ? kDark : kGrey,
                                            ),
                                          ),
                                        ),
                                        if (timeText.isNotEmpty)
                                          Text(
                                            timeText,
                                            style: TextStyle(fontSize: 11, color: kGrey),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(desc, style: TextStyle(fontSize: 12, color: kGrey)),
                                    if (noteText.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        noteText,
                                        style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: kGreen),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    if (proofUrls.isNotEmpty || completionNote.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: kCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: kBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.verified_outlined, size: 18, color: kGreen),
                                const SizedBox(width: 6),
                                Text(
                                  'Completion Proof',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                                ),
                              ],
                            ),
                            if (completionNote.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(completionNote, style: TextStyle(fontSize: 12, color: kDark, height: 1.4)),
                            ],
                            if (proofUrls.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: proofUrls.map((url) {
                                  return GestureDetector(
                                    onTap: () => showDialog<void>(
                                      context: context,
                                      builder: (ctx) => Dialog(
                                        backgroundColor: Colors.black,
                                        insetPadding: const EdgeInsets.all(12),
                                        child: Stack(
                                          children: [
                                            InteractiveViewer(
                                              child: Center(child: Image.network(url, fit: BoxFit.contain)),
                                            ),
                                            Positioned(
                                              right: 4,
                                              top: 4,
                                              child: IconButton(
                                                icon: const Icon(Icons.close, color: Colors.white),
                                                onPressed: () => Navigator.pop(ctx),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.network(
                                        url,
                                        width: 88,
                                        height: 88,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          width: 88,
                                          height: 88,
                                          color: kLightGreen,
                                          child: Icon(Icons.broken_image_outlined, color: kGrey),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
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
          },
        ),
      ),
    );
  }
}
