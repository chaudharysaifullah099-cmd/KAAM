import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import '../worker_screens/worker_sample_data.dart';
import 'sample_data.dart';
import 'worker_profile_screen.dart';

class TaskOffersScreen extends StatefulWidget {
  final String taskTitle;
  final String taskId;
  final int offerCount;

  const TaskOffersScreen({
    super.key,
    required this.taskTitle,
    this.taskId = '',
    required this.offerCount,
  });

  @override
  State<TaskOffersScreen> createState() => _TaskOffersScreenState();
}

class _TaskOffersScreenState extends State<TaskOffersScreen> {
  bool _accepting = false;
  int _streamTick = 0;

  String get _queryKey =>
      widget.taskId.isNotEmpty ? widget.taskId : widget.taskTitle;

  void _refresh() {
    setState(() => _streamTick++);
  }

  Future<void> accept(List<Map<String, String>> offers, int index, int? acceptedIndex) async {
    if (_accepting || acceptedIndex != null) return;
    final offer = offers[index];
    final workerName = offer['workerName']?.isNotEmpty == true ? offer['workerName']! : 'Worker';
    final price = offer['price']?.isNotEmpty == true ? offer['price']! : '0';
    final offerId = offer['id'] ?? '';
    if (offerId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This offer cannot be accepted because it is missing an ID.')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Accept this offer?'),
        content: Text('Hire $workerName for Rs. $price?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Accept'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;
    setState(() => _accepting = true);

    final result = await DatabaseService.instance.acceptOfferTransaction(offerId);
    if (!mounted) return;

    if (result['ok'] != true) {
      setState(() => _accepting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((result['message'] ?? 'Could not accept offer.').toString())),
      );
      return;
    }

    final resolvedTaskId = (result['taskId'] ?? widget.taskId).toString();
    final resolvedWorkerId = (result['workerId'] ?? offer['workerId'] ?? '').toString();
    final resolvedWorkerName = (result['workerName'] ?? workerName).toString();
    final resolvedPrice = (result['price'] ?? price).toString();
    final jobId = (result['jobId'] ?? '').toString();

    // Update local task/job state for immediate UI consistency.
    for (var i = 0; i < myTasks.length; i++) {
      final t = myTasks[i];
      final same = (resolvedTaskId.isNotEmpty && (t['docId'] == resolvedTaskId || t['taskId'] == resolvedTaskId))
          || t['title'] == widget.taskTitle;
      if (same) {
        final updated = Map<String, String>.from(t);
        updated['status'] = 'In Progress';
        updated['info'] = 'Rs. $resolvedPrice - Hired: $resolvedWorkerName';
        updated['action'] = 'Open Chat';
        updated['worker'] = resolvedWorkerName;
        updated['workerId'] = resolvedWorkerId;
        updated['taskId'] = resolvedTaskId;
        updated['docId'] = resolvedTaskId;
        updated['jobId'] = jobId;
        myTasks[i] = updated;
        break;
      }
    }

    final job = <String, String>{
      'title': widget.taskTitle,
      'client': UserSession.name.isEmpty ? 'Client' : UserSession.name,
      'worker': resolvedWorkerName,
      'status': 'In Progress',
      'amount': 'Rs. $resolvedPrice',
      'taskTitle': widget.taskTitle,
      'taskId': resolvedTaskId,
      'offerId': offerId,
      'jobId': jobId,
      'workerId': resolvedWorkerId,
      'clientId': UserSession.email,
    };
    final existingJob = myJobs.indexWhere((j) =>
        (jobId.isNotEmpty && j['jobId'] == jobId) ||
        (resolvedTaskId.isNotEmpty && j['taskId'] == resolvedTaskId) ||
        j['title'] == widget.taskTitle);
    if (existingJob >= 0) {
      final updated = Map<String, String>.from(myJobs[existingJob])..addAll(job);
      myJobs[existingJob] = updated;
    } else {
      myJobs.insert(0, job);
    }

    appState.addNotification(
      client: true,
      type: 'accepted',
      title: 'You accepted $resolvedWorkerName\'s offer for "${widget.taskTitle}"',
      extra: {
        'taskTitle': widget.taskTitle,
        'taskId': resolvedTaskId,
        'workerName': resolvedWorkerName,
      },
    );

    appState.markChanged();
    if (!mounted) return;
    setState(() => _accepting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Offer from $resolvedWorkerName accepted')),
    );
  }

  Widget _statusPill(String status) {
    Color bg;
    Color fg;
    switch (status.toLowerCase()) {
      case 'accepted':
        bg = kLightGreen;
        fg = kGreen;
        break;
      case 'rejected':
      case 'withdrawn':
        bg = const Color(0xFFFDECEC);
        fg = const Color(0xFFD64545);
        break;
      default:
        bg = const Color(0xFFFFF4E0);
        fg = const Color(0xFFB7791F);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: fg)),
    );
  }

  Widget offerCard(List<Map<String, String>> offers, int index, int? acceptedIndex) {
    final offer = offers[index];
    final status = (offer['status'] ?? 'Pending').toString();
    final accepted = status == 'Accepted' || acceptedIndex == index;
    final rejected = status == 'Rejected' || status == 'Withdrawn';
    final name = offer['workerName']?.isNotEmpty == true ? offer['workerName']! : 'Worker';
    final initials = initialsOf(name);
    final price = offer['price']?.isNotEmpty == true ? offer['price']! : '0';
    final message = offer['message']?.isNotEmpty == true ? offer['message']! : 'No message provided.';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accepted ? kGreen : kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: kGreen,
                child: Text(
                  initials,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kDark),
                    ),
                    const SizedBox(height: 2),
                    _statusPill(status),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Rs. $price',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: kGreen),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: TextStyle(fontSize: 12, color: kGrey, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              SmallButton(
                text: 'View Profile',
                onPressed: () {
                  final workerId = (offer['workerId'] ?? '').trim();
                  final worker = workerList.firstWhere(
                    (w) =>
                        (workerId.isNotEmpty &&
                            ((w['id'] ?? w['workerId'] ?? '').trim() == workerId)) ||
                        w['name'] == name,
                    orElse: () => {
                      'id': workerId,
                      'workerId': workerId,
                      'initials': initials,
                      'name': name,
                      'role': 'Worker',
                      'category': 'Other',
                      'score': '0',
                      'tasks': '0',
                      'city': '',
                      'bio': '',
                      'skills': '',
                    },
                  );
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => WorkerProfileScreen(worker: worker)),
                  );
                },
              ),
              SmallButton(
                text: accepted
                    ? 'Accepted'
                    : status == 'Withdrawn'
                        ? 'Withdrawn'
                        : rejected
                            ? 'Rejected'
                            : acceptedIndex != null
                                ? 'Not available'
                                : (_accepting ? 'Accepting...' : 'Accept'),
                filled: accepted,
                onPressed: (!accepted && !rejected && acceptedIndex == null && !_accepting)
                    ? () => accept(offers, index, acceptedIndex)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Offers', actions: [
        IconButton(
          tooltip: 'Refresh offers',
          icon: const Icon(Icons.refresh),
          onPressed: _refresh,
        ),
      ]),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, String>>>(
          key: ValueKey(_streamTick),
          stream: DatabaseService.instance.watchOffersForTask(_queryKey),
          builder: (context, snap) {
            final loading = snap.connectionState == ConnectionState.waiting && !snap.hasData;
            final offers = snap.data ?? const <Map<String, String>>[];
            final acceptedIdx = offers.indexWhere((o) => (o['status'] ?? '') == 'Accepted');
            final acceptedIndex = acceptedIdx >= 0 ? acceptedIdx : null;

            return RefreshIndicator(
              onRefresh: () async {
                _refresh();
                await Future<void>.delayed(const Duration(milliseconds: 250));
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ResponsiveWrapper(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.taskTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w700, color: kDark),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: kLightGreen,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.circle, size: 7, color: kGreen),
                                SizedBox(width: 4),
                                Text('Live', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kGreen)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        loading
                            ? 'Loading offers...'
                            : (offers.length == 1 ? '1 offer' : '${offers.length} offers'),
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                      const SizedBox(height: 16),
                      if (loading)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.only(top: 40),
                            child: CircularProgressIndicator(color: kGreen),
                          ),
                        )
                      else if (snap.hasError)
                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(Icons.error_outline, size: 40, color: kGrey),
                                const SizedBox(height: 8),
                                Text(
                                  'Could not load offers. Please try again.',
                                  style: TextStyle(fontSize: 13, color: kDark),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 10),
                                SmallButton(text: 'Retry', onPressed: _refresh),
                              ],
                            ),
                          ),
                        )
                      else if (offers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(Icons.inbox_outlined, size: 48, color: kGrey),
                                const SizedBox(height: 8),
                                Text(
                                  'No offers yet',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: kDark),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'New offers will appear here automatically.',
                                  style: TextStyle(fontSize: 12, color: kGrey),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...List.generate(
                          offers.length,
                          (i) => offerCard(offers, i, acceptedIndex),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
