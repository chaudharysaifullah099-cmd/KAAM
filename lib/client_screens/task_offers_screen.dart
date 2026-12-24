import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_profile_screen.dart';

class TaskOffersScreen extends StatefulWidget {
  final String taskTitle;
  final int offerCount;

  const TaskOffersScreen({
    super.key,
    required this.taskTitle,
    required this.offerCount,
  });

  @override
  State<TaskOffersScreen> createState() => _TaskOffersScreenState();
}

class _TaskOffersScreenState extends State<TaskOffersScreen> {
  bool _loading = true;
  List<Map<String, String>> _offers = [];
  int? acceptedIndex;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final offers = await DatabaseService.instance.getOffersForTask(widget.taskTitle);
    if (!mounted) return;
    setState(() {
      _offers = offers;
      _loading = false;
    });
  }

  Future<void> accept(int index) async {
    final offer = _offers[index];
    final workerName = offer['workerName']?.isNotEmpty == true ? offer['workerName']! : 'Worker';
    final price = offer['price']?.isNotEmpty == true ? offer['price']! : '0';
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

    DatabaseService.instance.updateTask(widget.taskTitle, {
      'status': 'In Progress',
      'info': 'Rs. $price - Hired: $workerName',
      'action': 'Open Chat',
      'worker': workerName,
    });
    // Update offer statuses (accepted + reject others) when IDs are available.
    final acceptedId = offer['id'] ?? '';
    for (final o in _offers) {
      final id = o['id'] ?? '';
      if (id.isEmpty) continue;
      DatabaseService.instance.updateOfferStatus(
        offerId: id,
        status: id == acceptedId ? 'Accepted' : 'Rejected',
      );
    }
    appState.addNotification(
      client: false,
      type: 'accepted',
      title: 'Your offer for "${widget.taskTitle}" was accepted',
    );
    setState(() {
      acceptedIndex = index;
      for (var i = 0; i < myTasks.length; i++) {
        if (myTasks[i]['title'] == widget.taskTitle) {
          final updated = Map<String, String>.from(myTasks[i]);
          updated['status'] = 'In Progress';
          updated['info'] = 'Rs. $price - Hired: $workerName';
          updated['action'] = 'Open Chat';
          updated['worker'] = workerName;
          myTasks[i] = updated;
          break;
        }
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Offer from $workerName accepted')),
    );
  }

  Widget offerCard(int index) {
    final offer = _offers[index];
    final accepted = acceptedIndex == index;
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
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kDark),
                    ),
                    Text(
                      'Offer for this task',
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
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SmallButton(
                text: 'View Profile',
                onPressed: () {
                  final worker = workerList.firstWhere(
                    (w) => w['name'] == name,
                    orElse: () => {
                      'initials': initials,
                      'name': name,
                      'role': 'Worker',
                      'category': 'Other',
                      'score': '90',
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
              const SizedBox(width: 8),
              SmallButton(
                text: accepted
                    ? 'Accepted'
                    : acceptedIndex != null
                        ? 'Not available'
                        : 'Accept',
                filled: accepted,
                onPressed: acceptedIndex == null ? () => accept(index) : null,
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
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.taskTitle,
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
    );
  }
}
