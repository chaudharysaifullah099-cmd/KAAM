import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/session.dart';
import '../client_screens/chat_screen.dart';
import '../client_screens/worker_actions.dart' show showReportUserDialog;
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'worker_sample_data.dart';

class MyJobsScreen extends StatefulWidget {
  // 'All', 'Active', 'Assigned', 'In Progress', 'CompletionRequested', 'Completed', or 'Cancelled'
  final String initialFilter;

  const MyJobsScreen({super.key, this.initialFilter = 'All'});

  @override
  State<MyJobsScreen> createState() => _MyJobsScreenState();
}

class _MyJobsScreenState extends State<MyJobsScreen> {
  final _picker = ImagePicker();
  final filters = ['All', 'Active', 'Assigned', 'In Progress', 'CompletionRequested', 'Completed', 'Cancelled'];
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
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      setState(() {
        _jobs = const [];
        _loading = false;
      });
      return;
    }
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

  List<String> _proofUrls(Map<String, String> job) {
    return (job['completionProofUrls'] ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.startsWith('https://') || e.startsWith('http://'))
        .toList();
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

  void _previewProof(String url) {
    showDialog<void>(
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
    );
  }

  void _showJobDetails(Map<String, String> job) {
    final client = (job['client'] ?? '').trim().isEmpty ? 'Client' : job['client']!.trim();
    final clientId = (job['clientId'] ?? job['ownerId'] ?? '').trim();
    final status = (job['status'] ?? '').trim();
    final jobId = (job['jobId'] ?? job['id'] ?? '').trim();
    final taskId = (job['taskId'] ?? '').trim();
    final tracking = (job['trackingStatus'] ?? '').trim();
    final trackingNote = (job['trackingNote'] ?? '').trim();
    final note = (job['completionNote'] ?? '').trim();
    final proofs = _proofUrls(job);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text((job['title'] ?? 'Job Details').toString()),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Client: $client'),
              const SizedBox(height: 6),
              Text('Amount: ${_formatJobAmount(job)}'),
              const SizedBox(height: 6),
              Text('Status: $status'),
              if (tracking.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Tracking: $tracking${trackingNote.isNotEmpty ? ' — $trackingNote' : ''}'),
              ],
              if (note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Completion note:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 2),
                Text(note, style: TextStyle(fontSize: 12, color: kGrey)),
              ],
              if (proofs.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Completion proof (${proofs.length}):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: proofs.map((u) {
                    return GestureDetector(
                      onTap: () => _previewProof(u),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(u, width: 64, height: 64, fit: BoxFit.cover),
                      ),
                    );
                  }).toList(),
                ),
              ],
              if (taskId.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Task ID: $taskId', style: TextStyle(fontSize: 11, color: kGrey)),
              ],
              if (jobId.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text('Job ID: $jobId', style: TextStyle(fontSize: 11, color: kGrey)),
              ],
            ],
          ),
        ),
        actions: [
          if (clientId.isNotEmpty)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                showReportUserDialog(context, targetId: clientId, targetName: client);
              },
              child: const Text('Report Client', style: TextStyle(color: Color(0xFFD64545))),
            ),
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

    final noteCtrl = TextEditingController();
    final List<XFile> pickedProofs = [];

    final submit = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Submit Completion Proof'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Attach work photos and a brief note as evidence for "${job['title']}". Client will confirm completion.',
                  style: TextStyle(fontSize: 12, color: kGrey, height: 1.4),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Completion summary (optional)',
                    hintText: 'What was completed?',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Proof photos (${pickedProofs.length}/4)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark),
                    ),
                    const Spacer(),
                    if (pickedProofs.length < 4)
                      TextButton.icon(
                        onPressed: () async {
                          final file = await _picker.pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 1600,
                            maxHeight: 1600,
                            imageQuality: 80,
                          );
                          if (file != null) {
                            setDialogState(() => pickedProofs.add(file));
                          }
                        },
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                        label: const Text('Add Photo'),
                      ),
                  ],
                ),
                if (pickedProofs.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(pickedProofs.length, (idx) {
                      return Chip(
                        label: Text(
                          'Photo ${idx + 1}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onDeleted: () => setDialogState(() => pickedProofs.removeAt(idx)),
                        visualDensity: VisualDensity.compact,
                      );
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Request completion')),
          ],
        ),
      ),
    );

    final completionNote = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (submit != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final proofUrls = <String>[];
      for (final file in pickedProofs) {
        final bytes = await file.readAsBytes();
        final parts = file.name.split('.');
        final ext = parts.length > 1 ? parts.last.toLowerCase() : 'jpg';
        final contentType = switch (ext) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => 'image/jpeg',
        };
        final url = await DatabaseService.instance.uploadCompletionProof(
          jobId: jobId,
          bytes: bytes,
          fileExtension: ext,
          contentType: contentType,
        );
        if (url != null && url.isNotEmpty) proofUrls.add(url);
      }

      final res = await DatabaseService.instance.requestJobCompletion(
        jobId,
        completionNote: completionNote,
        proofUrls: proofUrls,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['message'] ?? (res['ok'] == true ? 'Completion requested.' : 'Could not request completion.')).toString(),
          ),
        ),
      );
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
    final clientName = (job['client'] ?? 'Client').trim().isEmpty ? 'Client' : job['client']!.trim();
    final clientId = (job['clientId'] ?? job['ownerId'] ?? '').trim();
    final chat = SmallButton(
      text: 'Open Chat',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            name: clientName,
            subtitle: job['title'] ?? '',
            otherUserId: clientId,
          ),
        ),
      ),
    );
    final dispute = SmallButton(
      text: 'Raise Dispute',
      onPressed: _busy ? null : () => _raiseDispute(job),
    );
    final report = clientId.isEmpty
        ? null
        : SmallButton(
            text: 'Report Client',
            onPressed: _busy
                ? null
                : () => showReportUserDialog(context, targetId: clientId, targetName: clientName),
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
          ?report,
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
          ?report,
        ];
      case 'CompletionRequested':
        return [
          chat,
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Waiting for client confirmation.', style: TextStyle(fontSize: 12)),
          ),
          dispute,
          ?report,
        ];
      case 'Cancelled':
        return [
          chat,
          ?report,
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
          ?report,
        ];
    }
  }

  Widget jobCard(Map<String, String> job) {
    final client = (job['client'] ?? '').trim().isEmpty ? 'Client' : job['client']!.trim();
    final tracking = (job['trackingStatus'] ?? '').trim();
    final proofs = _proofUrls(job);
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
            if (tracking.isNotEmpty || proofs.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (tracking.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: kLightGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        tracking,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kGreen),
                      ),
                    ),
                  if (proofs.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: kSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kBorder),
                      ),
                      child: Text(
                        '${proofs.length} proof photo${proofs.length == 1 ? '' : 's'}',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kDark),
                      ),
                    ),
                ],
              ),
            ],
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
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      return Scaffold(
        backgroundColor: kSurface,
        appBar: kaamAppBar('My Jobs'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Worker admin approval is required before accessing jobs.',
              textAlign: TextAlign.center,
              style: TextStyle(color: kGrey),
            ),
          ),
        ),
      );
    }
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
