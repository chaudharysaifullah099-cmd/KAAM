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
  // Sample offers. These will come from Firebase later.
  final prices = ['3,800', '4,000', '3,500', '4,200', '3,900', '4,100'];
  final messages = [
    'I can start today and finish in two days.',
    'I have done similar work before. Happy to share samples.',
    'I can deliver quickly and make changes if needed.',
    'Available right now. Let me know the details.',
    'I will complete it with high quality.',
    'Ready to begin as soon as you accept.',
  ];

  int? acceptedIndex;

  int get count => widget.offerCount > workerList.length
      ? workerList.length
      : widget.offerCount;

  Future<void> accept(int index) async {
    final worker = workerList[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Accept this offer?'),
        content: Text('Hire ${worker['name']} for Rs. ${prices[index]}?'),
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
      'info': 'Rs. ${prices[index]} · Hired: ${worker['name']}',
      'action': 'Open Chat',
      'worker': worker['name'] ?? '',
    });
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
            updated['info'] = 'Rs. ${prices[index]} · Hired: ${worker['name']}';
            updated['action'] = 'Open Chat';
            updated['worker'] = worker['name'] ?? '';
            myTasks[i] = updated;
            break;
          }
        }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Offer from ${worker['name']} accepted')),
    );
  }

  Widget offerCard(int index) {
    final worker = workerList[index];
    final accepted = acceptedIndex == index;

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
                  worker['initials']!,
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
                      worker['name']!,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kDark),
                    ),
                    Text(
                      '${worker['role']} · KAAM Score ${worker['score']}',
                      style: TextStyle(fontSize: 11, color: kGrey),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Rs. ${prices[index]}',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: kGreen),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            messages[index],
            style: TextStyle(fontSize: 12, color: kGrey, height: 1.4),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SmallButton(
                text: 'View Profile',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => WorkerProfileScreen(worker: worker)),
                ),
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
                  count == 1 ? '1 offer' : '$count offers',
                  style: TextStyle(fontSize: 12, color: kGrey),
                ),
                const SizedBox(height: 16),
                if (count == 0)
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
                  ...List.generate(count, offerCard),
              ],
            ),
          ),
        ),
      ),
    );
  }
}