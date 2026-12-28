import 'package:flutter/material.dart';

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
  List<Map<String, String>> _jobs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final jobs = await DatabaseService.instance.getSavedJobs();
    if (!mounted) return;
    setState(() {
      _jobs = jobs;
      _loading = false;
    });
  }

  Future<void> _remove(String title) async {
    await DatabaseService.instance.removeSavedJob(title);
    if (!mounted) return;
    setState(() => _jobs.removeWhere((j) => j['title'] == title));
    showAppToast(context, 'Saved job removed');
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Saved Jobs'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(child: CircularProgressIndicator(color: kGreen)),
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
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: kBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(job['title'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                                const SizedBox(height: 4),
                                Text('${job['category'] ?? ''} • Rs. ${job['price'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: kGrey)),
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    SmallButton(text: 'Remove', onPressed: () => _remove(job['title'] ?? '')),
                                    SmallButton(
                                      text: 'View',
                                      filled: true,
                                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailsScreen(task: job))),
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
    );
  }
}
