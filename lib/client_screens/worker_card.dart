import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_actions.dart';
import 'worker_profile_screen.dart';

class WorkerCard extends StatelessWidget {
  final Map<String, String> worker;
  final bool compareMode;
  final bool selectedForCompare;
  final VoidCallback? onToggleCompare;
  final double? distanceKm;

  const WorkerCard({
    super.key,
    required this.worker,
    this.compareMode = false,
    this.selectedForCompare = false,
    this.onToggleCompare,
    this.distanceKm,
  });

  String? get _rateLabel {
    final raw = (worker['rate'] ?? worker['hourlyRate'] ?? '').trim();
    if (raw.isEmpty) return null;
    final numeric = int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numeric != null && numeric > 0) return 'Rs. ${formatAmount(numeric)}/hr';
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final experience = (worker['experience'] ?? '').trim();
    final rating = (worker['rating'] ?? '').trim();
    final rate = _rateLabel;

    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final saved = isWorkerSavedLocal(worker);
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: compareMode
              ? onToggleCompare
              : () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => WorkerProfileScreen(worker: worker)),
                  ),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selectedForCompare ? kGreen : kBorder,
                width: selectedForCompare ? 1.5 : 1,
              ),
              color: selectedForCompare ? kLightGreen.withValues(alpha: 0.35) : kCard,
            ),
            child: Row(
              children: [
                if (compareMode) ...[
                  Icon(
                    selectedForCompare ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: selectedForCompare ? kGreen : kGrey,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                ],
                UserAvatar(
                  imageUrl: worker['profileImageUrl'] ?? '',
                  initials: worker['initials'] ?? initialsOf(worker['name'] ?? 'W'),
                  radius: 24,
                  showOnlineDot: (worker['isOnline'] ?? '').isNotEmpty,
                  isOnline: worker['isOnline'] == 'true',
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    worker['name'] ?? 'Worker',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 14, fontWeight: FontWeight.w600, color: kDark),
                                  ),
                                ),
                                if (worker['verified'] == 'true') ...[
                                  const SizedBox(width: 4),
                                  const VerifiedBadge(compact: true),
                                ],
                              ],
                            ),
                          ),
                          if (rating.isNotEmpty)
                            Text(
                              '$rating ★',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF5A623),
                              ),
                            ),
                        ],
                      ),
                      Text(
                        [
                          worker['role'] ?? 'Worker',
                          if (experience.isNotEmpty) experience,
                          if (distanceKm != null)
                            distanceKm! < 1
                                ? '< 1 km'
                                : (distanceKm! < 10
                                    ? '${distanceKm!.toStringAsFixed(1)} km'
                                    : '~${distanceKm!.round()} km'),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'KAAM Score ${worker['score'] ?? '0'}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, color: kGreen),
                            ),
                            TextSpan(
                              text: ' · ${worker['tasks'] ?? '0'} tasks',
                              style: TextStyle(color: kGrey),
                            ),
                            if (rate != null)
                              TextSpan(
                                text: ' · $rate',
                                style: TextStyle(fontWeight: FontWeight.w600, color: kDark),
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
                const SizedBox(width: 6),
                if (!compareMode)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: saved ? 'Remove saved worker' : 'Save worker',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          saved ? Icons.bookmark : Icons.bookmark_border,
                          size: 20,
                          color: saved ? kGreen : kGrey,
                        ),
                        onPressed: () => toggleSaveWorker(context, worker),
                      ),
                      SmallButton(
                        text: 'View',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => WorkerProfileScreen(worker: worker)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
