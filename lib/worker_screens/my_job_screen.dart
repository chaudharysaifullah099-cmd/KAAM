import 'package:flutter/material.dart';

import '../client_screens/chat_screen.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'worker_sample_data.dart';

class MyJobsScreen extends StatefulWidget {
  // 'All', 'In Progress', 'CompletionRequested' or 'Completed'
  final String initialFilter;

  const MyJobsScreen({super.key, this.initialFilter = 'All'});

  @override
  State<MyJobsScreen> createState() => _MyJobsScreenState();
}

class _MyJobsScreenState extends State<MyJobsScreen> {
  final filters = ['All', 'In Progress', 'CompletionRequested', 'Completed'];
  late String filter = widget.initialFilter;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  List<Map<String, String>> _jobs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await DatabaseService.instance.getMyJobs();
      myJobs
        ..clear()
        ..addAll(items.map((e) => Map<String, String>.from(e)));
      if (!mounted) return;
      setState(() {
        _jobs = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your jobs. Please try again.';
        _loading = false;
      });
    }
  }

  List<Map<String, String>> get visibleJobs {
    if (filter == 'All') return _jobs;
    return _jobs.where((j) => j['status'] == filter).toList();
  }

  Future<bool> confirm(String title, String message, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> markDone(Map<String, String> job) async {
    if (_busy) return;
    final jobId = (job['jobId'] ?? job['id'] ?? '').toString();
    if (jobId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job ID missing. Refresh and try again.')));
      return;
    }
    final ok = await confirm(
      'Request completion?',
      '"${job['title']}" will be sent to the client for confirmation.',
      'Request completion',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.requestJobCompletion(jobId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Completion requested.' : 'Could not request completion.')).toString())));
      await _load();
      appState.markChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> actionsFor(Map<String, String> job) {
    switch (job['status']) {
      case 'In Progress':
        return [
          SmallButton(
            text: 'Open Chat',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatScreen(
                  name: job['client'] ?? 'Client',
                  subtitle: job['title'] ?? '',
                  otherUserId: job['clientId'] ?? job['ownerId'] ?? '',
                ),
              ),
            ),
          ),
          SmallButton(
            text: 'Request Completion',
            filled: true,
            onPressed: _busy ? null : () => markDone(job),
          ),
        ];
      case 'CompletionRequested':
        return [
          SmallButton(
            text: 'Open Chat',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatScreen(
                  name: job['client'] ?? 'Client',
                  subtitle: job['title'] ?? '',
                  otherUserId: job['clientId'] ?? job['ownerId'] ?? '',
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Waiting for client confirmation.', style: TextStyle(fontSize: 12)),
          ),
        ];
      default:
        return [
          SmallButton(
            text: 'View Earnings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const EarningsScreen()),
            ),
          ),
        ];
    }
  }

  Widget jobCard(Map<String, String> job) {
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
                  job['title'] ?? '',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: job['status'] ?? ''),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Rs. ${(job['price'] ?? job['amount'] ?? '').toString()} • ${(job['client'] ?? '').toString()}',
            style: TextStyle(fontSize: 12, color: kGrey),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actionsFor(job),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final jobs = visibleJobs;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('My Jobs'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: filters.map((f) {
                      return SelectChip(
                        label: f,
                        selected: filter == f,
                        onTap: () => setState(() => filter = f),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 30),
                      child: Center(
                        child: Column(children: [
                          Text(_error!, style: TextStyle(color: kGrey)),
                          const SizedBox(height: 10),
                          SmallButton(text: 'Retry', filled: true, onPressed: _load),
                        ]),
                      ),
                    )
                  else if (jobs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(
                        child: Text(
                          'No jobs here yet',
                          style: TextStyle(fontSize: 13, color: kGrey),
                        ),
                      ),
                    )
                  else
                    ...jobs.map(jobCard),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
