import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'chat_screen.dart';

class WorkerProfileScreen extends StatelessWidget {
  final Map<String, String> worker;

  const WorkerProfileScreen({super.key, required this.worker});

  // Sample reviews. These will come from Firebase later.
  static const reviews = <Map<String, String>>[
    {'name': 'Ayesha K.', 'text': 'Delivered on time and the work was great.'},
    {'name': 'Usman R.', 'text': 'Very polite and easy to work with.'},
  ];

  Future<void> hire(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Hire ${worker['name']}?'),
        content: const Text('A hire request will be sent to this worker.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send request'),
          ),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    // Firebase request will go here
    appState.addNotification(
      client: true,
      type: 'message',
      title: 'Hire request sent to ${worker['name']}',
      extra: {'target': worker['name'] ?? ''},
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Request sent to ${worker['name']}')),
    );
  }

  Widget statBox(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: kGreen),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget heading(String text) {
    return Text(
      text,
      style: TextStyle(
          fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final allReviews = [
      ...reviews.map((r) => {'name': r['name']!, 'text': r['text']!}),
      ...appState.reviews.where((r) => r['name'] == worker['name']),
    ];
    final skills = (worker['skills'] ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Worker Profile'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: kGreen,
                    child: Text(
                      worker['initials']!,
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                                Center(
                  child: Text(
                    worker['name']!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: kDark),
                  ),
                ),
                const SizedBox(height: 2),
                Center(
                  child: Text(
                    '${worker['role']} • ${worker['city']}',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: kGrey),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    statBox(worker['score']!, 'KAAM Score'),
                    const SizedBox(width: 10),
                    statBox(worker['tasks']!, 'Tasks Done'),
                  ],
                ),
                const SizedBox(height: 20),
                heading('About'),
                const SizedBox(height: 6),
                Text(
                  worker['bio'] ?? '',
                  style:
                  TextStyle(fontSize: 13, color: kGrey, height: 1.5),
                ),
                const SizedBox(height: 16),
                heading('Skills'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: skills.map((s) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: kLightGreen,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        s,
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: kGreen),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                heading('Reviews'),
                const SizedBox(height: 8),
                ...allReviews.map((r) {
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r['name']!,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: kDark),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          r['text']!,
                          style: TextStyle(fontSize: 12, color: kGrey),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 14),
                PrimaryButton(
                  text: 'Message',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        name: worker['name']!,
                        subtitle: worker['role'] ?? '',
                        otherUserId: worker['id'] ?? worker['workerId'] ?? worker['uid'] ?? '',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlineGreenButton(
                  text: 'Hire Now',
                  onPressed: () => hire(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}