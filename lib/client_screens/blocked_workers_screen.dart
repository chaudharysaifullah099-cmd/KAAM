import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_actions.dart';

class BlockedWorkersScreen extends StatefulWidget {
  const BlockedWorkersScreen({super.key});

  @override
  State<BlockedWorkersScreen> createState() => _BlockedWorkersScreenState();
}

class _BlockedWorkersScreenState extends State<BlockedWorkersScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await syncWorkerPreferences();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Blocked Workers'),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: appState,
          builder: (context, _) {
            final blocked = appState.blockedWorkersCache;
            if (_loading && blocked.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (blocked.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.block_outlined, size: 48, color: kGrey),
                      const SizedBox(height: 10),
                      Text('No blocked workers', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kDark)),
                      const SizedBox(height: 4),
                      Text(
                        'Workers you block will appear here and stay hidden from search.',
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
              itemCount: blocked.length,
              itemBuilder: (context, i) {
                final w = blocked[i];
                final name = w['name'] ?? 'Worker';
                final role = w['role'] ?? 'Worker';
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: kGrey,
                        child: Text(
                          w['initials'] ?? initialsOf(name),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                            Text(role, style: TextStyle(fontSize: 12, color: kGrey)),
                          ],
                        ),
                      ),
                      SmallButton(
                        text: 'Unblock',
                        onPressed: () => toggleBlockWorker(context, w),
                      ),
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
