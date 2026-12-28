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
  bool _loading = true;
  bool _accepting = false;
  String? _error;
  List<Map<String, String>> _offers = [];
  int? acceptedIndex;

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
      final offers = await DatabaseService.instance.getOffersForTask(widget.taskId.isNotEmpty ? widget.taskId : widget.taskTitle);
      if (!mounted) return;
      final accepted = offers.indexWhere((o) => (o['status'] ?? '') == 'Accepted');
      setState(() {
        _offers = offers;
        acceptedIndex = accepted >= 0 ? accepted : null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load offers. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> accept(int index) async {
    if (_accepting || acceptedIndex != null) return;
    final offer = _offers[index];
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
      await _load();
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
        updated['taskId'] = resolvedTaskId;
        updated['docId'] = resolvedTaskId;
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
      'clientId': UserSession.email, // local reference only; Firestore stores UID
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

    // Local client-side notification (worker notification is created atomically in Firestore).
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
    await _load();
    if (!mounted) return;
    setState(() => _accepting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Offer from $resolvedWorkerName accepted')),
    );
  }

  Widget offerCard(int index) {
    final offer = _offers[index];
    final status = (offer['status'] ?? 'Pending').toString();
    final accepted = status == 'Accepted' || acceptedIndex == index;
    final rejected = status == 'Rejected';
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
                    Text(
                      'Offer for this task',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: kGrey),
                    ),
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
                    : rejected
                        ? 'Rejected'
                        : acceptedIndex != null
                            ? 'Not available'
                            : (_accepting ? 'Accepting...' : 'Accept'),
                filled: accepted,
                onPressed: (!accepted && !rejected && acceptedIndex == null && !_accepting)
                    ? () => accept(index)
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
      appBar: kaamAppBar('Offers'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.taskTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 4),
                Text(
                  _loading
                      ? 'Loading offers...'
                      : (_offers.length == 1 ? '1 offer' : '${_offers.length} offers'),
                  style: TextStyle(fontSize: 12, color: kGrey),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Center(child: Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: CircularProgressIndicator(color: kGreen),
                  ))
                else if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.error_outline, size: 40, color: kGrey),
                          const SizedBox(height: 8),
                          Text(_error!, style: TextStyle(fontSize: 13, color: kDark), textAlign: TextAlign.center),
                          const SizedBox(height: 10),
                          SmallButton(text: 'Retry', onPressed: _load),
                        ],
                      ),
                    ),
                  )
                else if (_offers.isEmpty)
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
                            'Workers will send their offers soon.',
                            style: TextStyle(fontSize: 12, color: kGrey),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...List.generate(_offers.length, offerCard),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
