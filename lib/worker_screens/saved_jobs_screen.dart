import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'task_detail_screen.dart';

class SavedJobsScreen extends StatefulWidget {
  const SavedJobsScreen({super.key});

  @override
  State<SavedJobsScreen> createState() => _SavedJobsScreenState();
}

class _SavedJobsScreenState extends State<SavedJobsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, String>> _jobs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _savedKey(Map<String, String> job) {
    final taskId = (job['taskId'] ?? job['docId'] ?? '').trim();
    return taskId.isNotEmpty ? taskId : (job['title'] ?? '').trim();
  }

  String _subtitle(Map<String, String> job) {
    final category = (job['category'] ?? '').trim();
    final rawPrice = (job['price'] ?? '').trim().isNotEmpty
        ? job['price']!.trim()
        : (job['budget'] ?? '').trim();
    final cleanPrice = rawPrice.replaceFirst(RegExp(r'^rs\.?\s*', caseSensitive: false), '').trim();
    final parts = <String>[
      if (category.isNotEmpty) category,
      cleanPrice.isEmpty ? 'Budget TBD' : 'Rs. $cleanPrice',
    ];
    return parts.join(' • ');
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final jobs = await DatabaseService.instance.getSavedJobs();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load saved jobs. Please try again.';
      });
    }
  }

  Future<void> _remove(Map<String, String> job) async {
    final key = _savedKey(job);
    await DatabaseService.instance.removeSavedJob(key);
    if (!mounted) return;
    setState(() => _jobs.removeWhere((j) => _savedKey(j) == key));
    showAppToast(context, 'Saved job removed');
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      return Scaffold(
        backgroundColor: kSurface,
        appBar: kaamAppBar('Saved Jobs'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Worker admin approval is required before accessing saved jobs.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kGrey),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Saved Jobs'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(child: CircularProgressIndicator(color: kGreen)),
                    )
                  : _error != null
                      ? Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Center(
                            child: Column(
                              children: [
                                Text(_error!, style: TextStyle(fontSize: 13, color: kGrey)),
                                const SizedBox(height: 10),
                                SmallButton(text: 'Retry', filled: true, onPressed: _load),
                              ],
                            ),
                          ),
                        )
                      : _jobs.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.only(top: 40),
                              child: Center(
                                child: Text('No saved jobs yet.', style: TextStyle(fontSize: 13, color: kGrey)),
                              ),
                            )
                          : Column(
                              children: _jobs.map((job) {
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
                                      Text(
                                        job['title'] ?? '',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _subtitle(job),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: kGrey),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        alignment: WrapAlignment.end,
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          SmallButton(text: 'Remove', onPressed: () => _remove(job)),
                                          SmallButton(
                                            text: 'View',
                                            filled: true,
                                            onPressed: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(builder: (_) => TaskDetailsScreen(task: job)),
                                            ).then((_) {
                                              if (mounted) _load();
                                            }),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
            ),
          ),
        ),
      ),
    );
  }
}
