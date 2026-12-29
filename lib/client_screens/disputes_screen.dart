import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../widgets/widgets.dart';

class DisputesScreen extends StatefulWidget {
  const DisputesScreen({super.key});

  @override
  State<DisputesScreen> createState() => _DisputesScreenState();
}

class _DisputesScreenState extends State<DisputesScreen> {
  int _refreshTick = 0;

  String _timeLabel(dynamic v) {
    if (v is! num) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(v.toInt()).toLocal();
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    return '$day/$month/${dt.year}';
  }

  Widget _statusChip(String status) {
    final s = status.toLowerCase();
    Color bg;
    Color fg;
    if (s == 'resolved') {
      bg = kLightGreen;
      fg = kGreen;
    } else if (s == 'rejected') {
      bg = const Color(0xFFFDECEC);
      fg = const Color(0xFFD64545);
    } else if (s == 'reviewing') {
      bg = const Color(0xFFE8F1FD);
      fg = const Color(0xFF2B6CB0);
    } else {
      bg = const Color(0xFFFFF4E0);
      fg = const Color(0xFFB7791F);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        status.isEmpty ? 'open' : status,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('My Disputes', actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
          onPressed: () => setState(() => _refreshTick++),
        ),
      ]),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          key: ValueKey(_refreshTick),
          stream: DatabaseService.instance.watchMyDisputes(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Could not load disputes.', style: TextStyle(color: kGrey)),
                      const SizedBox(height: 8),
                      SmallButton(text: 'Retry', onPressed: () => setState(() => _refreshTick++)),
                    ],
                  ),
                ),
              );
            }
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final items = snap.data ?? const [];
            if (items.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.gavel_outlined, size: 48, color: kGrey),
                      const SizedBox(height: 10),
                      Text('No disputes submitted', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kDark)),
                      const SizedBox(height: 4),
                      Text(
                        'If you have an issue with an active job, open My Tasks → menu → Raise dispute.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                    ],
                  ),
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final d = items[i];
                final reason = (d['reason'] ?? 'Dispute').toString();
                final details = (d['details'] ?? '').toString().trim();
                final resolution = (d['resolution'] ?? '').toString().trim();
                final status = (d['status'] ?? 'open').toString();
                final taskId = (d['taskId'] ?? '').toString();
                final date = _timeLabel(d['createdAt']);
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
                          Expanded(
                            child: Text(
                              reason,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                            ),
                          ),
                          _statusChip(status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (taskId.isNotEmpty) 'Task: $taskId',
                          if (date.isNotEmpty) date,
                        ].join(' · '),
                        style: TextStyle(fontSize: 11, color: kGrey),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(details, style: TextStyle(fontSize: 12, color: kDark)),
                      ],
                      if (resolution.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: kLightGreen.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Resolution: $resolution',
                            style: TextStyle(fontSize: 12, color: kDark),
                          ),
                        ),
                      ],
                    ],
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
