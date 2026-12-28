import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'worker_profile_screen.dart';

class WorkerCard extends StatelessWidget {
  final Map<String, String> worker;

  const WorkerCard({super.key, required this.worker});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: kGreen,
            child: Text(
              worker['initials']!,
              style: const TextStyle(
                  fontSize: 14,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                ),
                Text(
                  worker['role']!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: kGrey),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'KAAM Score ${worker['score']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: kGreen),
                      ),
                      TextSpan(
                        text: ' · ${worker['tasks']} tasks done',
                        style: TextStyle(color: kGrey),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 0,
            child: SmallButton(
              text: 'View Profile',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => WorkerProfileScreen(worker: worker)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}