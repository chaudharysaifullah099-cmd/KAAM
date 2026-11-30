import 'package:flutter/material.dart';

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

  bool get applied => appliedTasks.contains(task['title']);

  Future<void> sendOffer() async {
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => SendOfferScreen(task: task)),
    );

    if (!mounted || result == null) return;

    final job = <String, String>{
      'title': task['title']!,
      'status': 'Pending',
      'price': result['price'] ?? task['price']!,
      'client': task['client'] ?? 'Client',
    };
    setState(() {
      appliedTasks.add(task['title']!);
      myJobs.insert(0, job);
    });
    DatabaseService.instance.addJob(job);

    appState.addNotification(
      client: false,
      type: 'task',
      title: 'Your offer for "${task['title']}" was sent',
      extra: {'target': task['title'] ?? ''},
    );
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
    final km = task['km'] ?? '';
    final where = km.isEmpty ? task['where']! : '${task['where']} · $km km away';

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Task Details'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CategoryBadge(label: task['category']!),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task['due']!,
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  task['title']!,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 6),
                Text(
                  'Rs. ${task['price']}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kGreen),
                ),
                const SizedBox(height: 16),
                infoRow(Icons.location_on_outlined, where),
                infoRow(Icons.schedule, task['posted'] ?? ''),
                infoRow(Icons.person_outline, task['client'] ?? 'Client'),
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
                PrimaryButton(
                  text: applied ? 'Offer Sent' : 'Send Offer',
                  onPressed: applied ? null : sendOffer,
                ),
                const SizedBox(height: 12),
                OutlineGreenButton(
                  text: 'Message Client',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        name: task['client'] ?? 'Client',
                        subtitle: task['title']!,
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