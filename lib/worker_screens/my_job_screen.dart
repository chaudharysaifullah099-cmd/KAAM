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
  final filters = ['All', 'Active', 'Assigned', 'In Progress', 'CompletionRequested', 'Completed'];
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

  static String _normStatus(String raw) =>
      raw.trim().toLowerCase().replaceAll(' ', '').replaceAll('_', '');

  static String _formatJobAmount(Map<String, String> job) {
    final p = (job['price'] ?? '').trim();
    final a = (job['amount'] ?? '').trim();
    final raw = p.isNotEmpty ? p : a;
    final clean = raw.replaceFirst(RegExp(r'^rs\.?\s*', caseSensitive: false), '').trim();
    return clean.isEmpty ? 'Amount TBD' : 'Rs. $clean';
  }

  List<Map<String, String>> get visibleJobs {
    if (filter == 'All') return _jobs;
    if (filter == 'Active') {
      return _jobs.where((j) {
        final s = _normStatus(j['status'] ?? '');
        return s == 'assigned' || s == 'inprogress' || s == 'completionrequested';
      }).toList();
    }
    final target = _normStatus(filter);
    return _jobs.where((j) => _normStatus(j['status'] ?? '') == target).toList();
  }

  void _showJobDetails(Map<String, String> job) {
    final client = (job['client'] ?? '').trim().isEmpty ? 'Client' : job['client']!.trim();
    final status = (job['status'] ?? '').trim();
    final jobId = (job['jobId'] ?? job['id'] ?? '').trim();
    final taskId = (job['taskId'] ?? '').trim();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text((job['title'] ?? 'Job Details').toString()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Client: $client'),
            const SizedBox(height: 6),
            Text('Amount: ${_formatJobAmount(job)}'),
            const SizedBox(height: 6),
            Text('Status: $status'),
            if (taskId.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Task ID: $taskId', style: TextStyle(fontSize: 12, color: kGrey)),
            ],
            if (jobId.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Job ID: $jobId', style: TextStyle(fontSize: 12, color: kGrey)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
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

  Future<void> _showTrackingUpdateSheet(Map<String, String> job) async {
    if (_busy) return;
    final jobId = (job['jobId'] ?? job['id'] ?? '').toString().trim();
    if (jobId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Job ID missing. Refresh and try again.')),
      );
      return;
    }
    const stages = ['On the Way', 'Arrived', 'Working'];
    String selectedStage = stages.first;
    final etaCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Update Arrival Status'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: stages
                      .map((s) => ChoiceChip(
                            label: Text(s),
                            selected: selectedStage == s,
                            onSelected: (_) => setDialogState(() => selectedStage = s),
                          ))
                      .toList(),
                ),
                if (selectedStage == 'On the Way') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: etaCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ETA in minutes (optional)',
                      hintText: 'e.g. 20',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note for client (optional)',
                    hintText: 'e.g. Near the main gate',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send Update')),
          ],
        ),
      ),
    );
    final etaMinutes = int.tryParse(etaCtrl.text.trim());
    final note = noteCtrl.text.trim();
    etaCtrl.dispose();
    noteCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.updateJobTracking(
        jobId: jobId,
        stage: selectedStage,
        note: note,
        etaMinutes: selectedStage == 'On the Way' ? etaMinutes : null,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['message'] ?? (res['ok'] == true ? 'Tracking updated.' : 'Could not update status.')).toString(),
          ),
        ),
      );
      if (res['ok'] == true) {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  Future<void> _raiseDispute(Map<String, String> job) async {
    if (_busy) return;
    final taskId = (job['taskId'] ?? '').toString().trim();
    if (taskId.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task ID missing. Refresh and try again.')));
      return;
    }
    final reasonCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Raise dispute'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (required)')),
          TextField(controller: detailsCtrl, decoration: const InputDecoration(labelText: 'Details (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
        ],
      ),
    );
    if (ok != true) {
      reasonCtrl.dispose();
      detailsCtrl.dispose();
      return;
    }
    final reason = reasonCtrl.text.trim();
    final details = detailsCtrl.text.trim();
    reasonCtrl.dispose();
    detailsCtrl.dispose();
    if (reason.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reason is required.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.createDispute(taskId: taskId, reason: reason, details: details);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Dispute submitted.' : 'Could not submit dispute.')).toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> startWork(Map<String, String> job) async {
    if (_busy) return;
    final jobId = (job['jobId'] ?? job['id'] ?? '').toString();
    if (jobId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job ID missing. Refresh and try again.')));
      return;
    }
    final ok = await confirm(
      'Start work?',
      'Mark "${job['title']}" as started?',
      'Start Work',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.startJob(jobId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text((res['message'] ?? (res['ok'] == true ? 'Work started.' : 'Could not start work.')).toString())));
      if (res['ok'] == true) {
        await _load();
        appState.markChanged();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> actionsFor(Map<String, String> job) {
    final chat = SmallButton(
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
    );
    final dispute = SmallButton(
      text: 'Raise Dispute',
      onPressed: _busy ? null : () => _raiseDispute(job),
    );
    switch (job['status']) {
      case 'Assigned':
        return [
          chat,
          SmallButton(
            text: 'Update Status',
            onPressed: _busy ? null : () => _showTrackingUpdateSheet(job),
          ),
          SmallButton(
            text: 'Start Work',
            filled: true,
            onPressed: _busy ? null : () => startWork(job),
          ),
          dispute,
        ];
      case 'In Progress':
        return [
          chat,
          SmallButton(
            text: 'Update Status',
            onPressed: _busy ? null : () => _showTrackingUpdateSheet(job),
          ),
          SmallButton(
            text: 'Request Completion',
            filled: true,
            onPressed: _busy ? null : () => markDone(job),
          ),
          dispute,
        ];
      case 'CompletionRequested':
        return [
          chat,
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Waiting for client confirmation.', style: TextStyle(fontSize: 12)),
          ),
          dispute,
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
    final client = (job['client'] ?? '').trim().isEmpty ? 'Client' : job['client']!.trim();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _showJobDetails(job),
      child: Container(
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
              '${_formatJobAmount(job)} • $client',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
