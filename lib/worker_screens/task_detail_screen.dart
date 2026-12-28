import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/chat_screen.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'send_offer_screen.dart';
import 'worker_sample_data.dart';
import 'worker_task_card.dart';

class TaskDetailsScreen extends StatefulWidget {
  final Map<String, String> task;

  const TaskDetailsScreen({super.key, required this.task});

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen> {
  Map<String, String> get task => widget.task;
  bool _saving = false;
  bool _saved = false;
  bool _checkedSaved = false;
  bool _submittingOffer = false;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  bool get _isOwnTask => (task['ownerId'] ?? '') == _uid;
  bool get applied => appliedTasks.contains(task['title']);

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final saved = await DatabaseService.instance.isJobSaved(task['title'] ?? '');
    if (!mounted) return;
    setState(() {
      _saved = saved;
      _checkedSaved = true;
    });
  }

  Future<void> _toggleSaved() async {
    if (_saving) return;
    setState(() => _saving = true);
    final title = task['title'] ?? '';
    if (_saved) {
      await DatabaseService.instance.removeSavedJob(title);
    } else {
      await DatabaseService.instance.saveJob(task);
    }
    if (!mounted) return;
    setState(() {
      _saved = !_saved;
      _saving = false;
    });
    showAppToast(context, _saved ? 'Job saved' : 'Job removed from saved');
  }

  Future<void> sendOffer() async {
    if (_submittingOffer) return;
    if (!UserSession.canAccessWorkerPortal) {
      showAppToast(context, 'Worker admin approval is required before submitting offers.');
      return;
    }
    if (_isOwnTask) {
      showAppToast(context, 'You cannot send an offer on your own task.');
      return;
    }
    final formResult = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => SendOfferScreen(task: task)),
    );

    if (!mounted || formResult == null) return;

    final offer = <String, String>{
      'taskId': (task['taskId'] ?? task['docId'] ?? task['id'] ?? '').toString(),
      'taskTitle': task['title'] ?? '',
      'taskOwnerId': task['ownerId'] ?? '',
      'workerName': workerName,
      'price': formResult['price'] ?? task['price'] ?? '',
      'message': formResult['message'] ?? '',
    };

    setState(() => _submittingOffer = true);
    final result = await DatabaseService.instance.submitOffer(offer);
    if (!mounted) return;
    if (result['ok'] != true) {
      setState(() => _submittingOffer = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((result['message'] ?? 'Could not send offer.').toString())),
      );
      return;
    }

    setState(() {
      appliedTasks.add(task['title'] ?? '');
      _submittingOffer = false;
    });

    appState.addNotification(
      client: false,
      type: 'task',
      title: 'Your offer for "${task['title']}" was sent',
      extra: {'target': task['title'] ?? ''},
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Offer sent')));
  }

  Widget infoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 16, color: kGrey),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: kDark),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    if (UserSession.isWorker && !UserSession.canAccessWorkerPortal) {
      final status = UserSession.workerApprovalStatus.trim().toLowerCase();
      final msg = UserSession.isAccountSuspended
          ? 'Your account is suspended. Task details are unavailable.'
          : !UserSession.isWorkerProfileComplete
              ? 'Complete your worker profile and get admin approval before accessing task details.'
              : status == 'pending'
                  ? 'Your worker verification is pending admin approval. Task details are locked until approval.'
                  : status == 'rejected'
                      ? 'Your worker verification was rejected. Task details are locked until admin approval.'
                      : 'Worker admin approval is required before accessing task details.';
      return Scaffold(
        backgroundColor: kSurface,
        appBar: kaamAppBar('Task Details'),
        body: SafeArea(
          child: ResponsiveWrapper(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline, size: 44, color: kGrey),
                    const SizedBox(height: 12),
                    Text(
                      'Worker approval required',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kDark),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(msg, textAlign: TextAlign.center, style: TextStyle(color: kGrey, height: 1.4)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final km = task['km'] ?? '';
    final where = km.isEmpty ? (task['where'] ?? '') : '${task['where']} • $km km away';

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(
        'Task Details',
        actions: [
          IconButton(
            tooltip: _saved ? 'Remove saved job' : 'Save job',
            onPressed: _checkedSaved ? _toggleSaved : null,
            icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_border, color: kGreen),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CategoryBadge(label: task['category'] ?? 'Other'),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task['due'] ?? '',
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  task['title'] ?? '',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 6),
                Text(
                  'Rs. ${task['price'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kGreen),
                ),
                const SizedBox(height: 16),
                infoRow(Icons.location_on_outlined, where),
                infoRow(Icons.schedule, task['posted'] ?? ''),
                infoRow(Icons.person_outline, task['client'] ?? 'Client'),
                infoRow(Icons.work_outline, task['mode'] ?? 'Remote'),
                const SizedBox(height: 8),
                Text(
                  'Description',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 6),
                Text(
                  task['description'] ?? '',
                  style:
                  TextStyle(fontSize: 13, color: kGrey, height: 1.5),
                ),
                const SizedBox(height: 24),
                if (_isOwnTask)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kLightGreen,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kBorder),
                    ),
                    child: Text(
                      'This is your own task. You cannot send an offer on it.',
                      style: TextStyle(fontSize: 12, color: kDark),
                    ),
                  )
                else if (!UserSession.canAccessWorkerPortal)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF0D48A)),
                    ),
                    child: Text(
                      'Admin approval is required before you can submit offers. Please complete verification and wait for approval.',
                      style: TextStyle(fontSize: 12, color: kDark),
                    ),
                  )
                else
                  PrimaryButton(
                    text: applied ? 'Offer Sent' : (_submittingOffer ? 'Sending...' : 'Send Offer'),
                    onPressed: (applied || _submittingOffer) ? null : sendOffer,
                  ),
                const SizedBox(height: 12),
                OutlineGreenButton(
                  text: 'Message Client',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        name: task['client'] ?? 'Client',
                        subtitle: task['title'] ?? '',
                        otherUserId: task['ownerId'] ?? task['clientId'] ?? '',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
