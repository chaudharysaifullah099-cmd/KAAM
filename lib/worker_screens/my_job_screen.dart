import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/chat_screen.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'worker_sample_data.dart';

class MyJobsScreen extends StatefulWidget {
  // 'All', 'Pending', 'In Progress' or 'Completed'
  final String initialFilter;

  const MyJobsScreen({super.key, this.initialFilter = 'All'});

  @override
  State<MyJobsScreen> createState() => _MyJobsScreenState();
}

class _MyJobsScreenState extends State<MyJobsScreen> {
  final filters = ['All', 'Pending', 'In Progress', 'Completed'];
  late String filter = widget.initialFilter;

  List<Map<String, String>> get visibleJobs {
    if (filter == 'All') return myJobs;
    return myJobs.where((j) => j['status'] == filter).toList();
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
    return ok == true;
  }

  Future<void> markDone(Map<String, String> job) async {
    final ok = await confirm(
      'Mark as completed?',
      '"${job['title']}" will be marked as done.',
      'Mark done',
    );
    if (!ok || !mounted) return;

    setState(() => job['status'] = 'Completed');
    final earning = <String, String>{
      'title': job['title'] ?? 'Task',
      'date': 'Just now',
      'amount': (job['price'] ?? '0').replaceAll(',', ''),
      'status': 'Pending',
    };
    earnings.add(earning);
    DatabaseService.instance.updateJob(job['title'] ?? '', {
      'status': 'Completed',
    });
    DatabaseService.instance.addEarning(earning);
    appState.addNotification(
      client: true,
      type: 'completed',
      title: '"${job['title']}" was marked completed',
      extra: {
        'target': job['title'] ?? '',
        'worker': UserSession.name.isEmpty ? 'Worker' : UserSession.name,
      },
    );
  }

  Future<void> withdraw(Map<String, String> job) async {
    final ok = await confirm(
      'Withdraw offer?',
      'Your offer for "${job['title']}" will be removed.',
      'Withdraw',
    );
    if (!ok || !mounted) return;

    setState(() {
      myJobs.remove(job);
      appliedTasks.remove(job['title']);
    });
    DatabaseService.instance.deleteJob(job['title'] ?? '');
    appState.markChanged();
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
            text: 'Mark Done',
            filled: true,
            onPressed: () => markDone(job),
          ),
        ];
      case 'Pending':
        return [
          SmallButton(text: 'Withdraw', onPressed: () => withdraw(job)),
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
                  job['title']!,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: job['status']!),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Rs. ${job['price']} · ${job['client']}',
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
        child: SingleChildScrollView(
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
                if (jobs.isEmpty)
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
    );
  }
}