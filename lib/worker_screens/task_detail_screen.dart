import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/chat_screen.dart';
import '../client_screens/worker_actions.dart' show showReportUserDialog;
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'my_offers_screen.dart';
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
  String? _existingOfferStatus;

  String? get _uid {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }
  String get _taskId => (task['taskId'] ?? task['docId'] ?? task['id'] ?? '').trim();
  String get _savedKey => _taskId.isNotEmpty ? _taskId : (task['title'] ?? '').trim();
  bool get _isOwnTask => _uid != null && _uid!.isNotEmpty && (task['ownerId'] ?? '') == _uid;
  bool get _hasActiveOffer {
    final s = (_existingOfferStatus ?? '').trim().toLowerCase();
    return s == 'pending' || s == 'accepted';
  }
  String get _currentWorkerName {
    final name = UserSession.name.trim();
    return name.isEmpty ? 'Worker' : name;
  }

  String get _priceDisplay {
    final raw = (task['price'] ?? '').trim().isNotEmpty
        ? task['price']!.trim()
        : (task['budget'] ?? '').trim();
    final clean = raw.replaceFirst(RegExp(r'^rs\.?\s*', caseSensitive: false), '').trim();
    return clean.isEmpty ? 'Budget TBD' : 'Rs. $clean';
  }

  String get _whereDisplay {
    final km = (task['km'] ?? '').trim();
    final base = (task['where'] ?? '').trim().isNotEmpty
        ? task['where']!.trim()
        : ((task['location'] ?? '').trim().isNotEmpty
            ? task['location']!.trim()
            : (task['mode'] ?? task['workType'] ?? '').trim());
    if (base.isEmpty) return 'Location not specified';
    return km.isEmpty ? base : '$base • $km km away';
  }

  String get _modeDisplay {
    final mode = (task['mode'] ?? '').trim().isNotEmpty
        ? task['mode']!.trim()
        : (task['workType'] ?? '').trim();
    return mode.isEmpty ? 'Not specified' : mode;
  }

  @override
  void initState() {
    super.initState();
    _loadSaved();
    _loadExistingOffer();
  }

  @override
  void didUpdateWidget(covariant TaskDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldTaskId = (oldWidget.task['taskId'] ?? oldWidget.task['docId'] ?? oldWidget.task['id'] ?? '').trim();
    final oldTitle = (oldWidget.task['title'] ?? '').trim();
    if (oldTaskId != _taskId || oldTitle != (task['title'] ?? '').trim()) {
      _existingOfferStatus = null;
      _checkedSaved = false;
      _loadSaved();
      _loadExistingOffer();
    }
  }

  Future<void> _loadSaved() async {
    final saved = await DatabaseService.instance.isJobSaved(_savedKey);
    if (!mounted) return;
    setState(() {
      _saved = saved;
      _checkedSaved = true;
    });
  }

  Future<void> _loadExistingOffer() async {
    if (_taskId.isEmpty) return;
    try {
      final offers = await DatabaseService.instance.getMyOffers();
      if (!mounted) return;
      String? active;
      for (final o in offers) {
        if ((o['taskId'] ?? '').trim() != _taskId) continue;
        final s = (o['status'] ?? '').trim();
        final sl = s.toLowerCase();
        if (sl == 'pending' || sl == 'accepted') {
          active = s;
          break;
        }
      }
      setState(() => _existingOfferStatus = active);
    } catch (_) {
      // Non-fatal: backend still enforces duplicate offer checks.
    }
  }

  Future<void> _toggleSaved() async {
    if (_saving) return;
    setState(() => _saving = true);
    if (_saved) {
      await DatabaseService.instance.removeSavedJob(_savedKey);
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
    if (_submittingOffer || _hasActiveOffer) return;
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
      'taskId': _taskId,
      'taskTitle': task['title'] ?? '',
      'taskOwnerId': task['ownerId'] ?? '',
      'workerName': _currentWorkerName,
      'price': formResult['price'] ?? task['price'] ?? task['budget'] ?? '',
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
      _existingOfferStatus = (result['status'] ?? 'Pending').toString();
      _submittingOffer = false;
    });
    appState.markChanged();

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
    final posted = (task['posted'] ?? '').trim();
    final clientName = (task['client'] ?? '').trim().isEmpty ? 'Client' : task['client']!.trim();
    final offerButtonText = _hasActiveOffer
        ? ((_existingOfferStatus ?? '').toLowerCase() == 'accepted' ? 'Offer Accepted' : 'Offer Sent (Pending)')
        : (_submittingOffer ? 'Sending...' : 'Send Offer');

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
          if (!_isOwnTask && (task['ownerId'] ?? task['clientId'] ?? '').trim().isNotEmpty)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'report_client') {
                  await showReportUserDialog(
                    context,
                    targetId: (task['ownerId'] ?? task['clientId'] ?? '').trim(),
                    targetName: clientName,
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'report_client',
                  child: Text('Report client', style: TextStyle(color: Color(0xFFD64545))),
                ),
              ],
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
                    CategoryBadge(label: (task['category'] ?? '').trim().isEmpty ? 'Other' : task['category']!.trim()),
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
                  _priceDisplay,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kGreen),
                ),
                const SizedBox(height: 16),
                infoRow(Icons.location_on_outlined, _whereDisplay),
                if (posted.isNotEmpty) infoRow(Icons.schedule, posted),
                infoRow(Icons.person_outline, clientName),
                infoRow(Icons.work_outline, _modeDisplay),
                const SizedBox(height: 8),
                Text(
                  'Description',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 6),
                Text(
                  (task['description'] ?? '').trim().isEmpty
                      ? 'No description provided.'
                      : task['description']!.trim(),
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
                else ...[
                  PrimaryButton(
                    text: offerButtonText,
                    onPressed: (_hasActiveOffer || _submittingOffer) ? null : sendOffer,
                  ),
                  if (_hasActiveOffer) ...[
                    const SizedBox(height: 10),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const MyOffersScreen()),
                        ).then((_) {
                          if (mounted) _loadExistingOffer();
                        }),
                        child: const Text('Manage in My Offers'),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                OutlineGreenButton(
                  text: 'Message Client',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        name: clientName,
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
