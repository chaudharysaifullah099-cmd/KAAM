import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'chat_screen.dart';
import 'location_helper.dart';
import 'sample_data.dart';
import 'worker_actions.dart';

class WorkerProfileScreen extends StatefulWidget {
  final Map<String, String> worker;

  const WorkerProfileScreen({super.key, required this.worker});

  @override
  State<WorkerProfileScreen> createState() => _WorkerProfileScreenState();
}

class _WorkerProfileScreenState extends State<WorkerProfileScreen> {
  Map<String, String> get worker => widget.worker;
  List<Map<String, String>> _reviews = const [];
  bool _loadingReviews = false;

  String get _workerId =>
      (worker['id'] ?? worker['workerId'] ?? worker['uid'] ?? '').trim();

  @override
  void initState() {
    super.initState();
    _loadReviews();
    syncWorkerPreferences();
  }

  Future<void> _loadReviews() async {
    if (_workerId.isEmpty) {
      setState(() {
        _reviews = appState.reviews
            .where((r) => (r['name'] ?? '') == (worker['name'] ?? ''))
            .toList();
      });
      return;
    }
    setState(() => _loadingReviews = true);
    try {
      final items = await DatabaseService.instance.getReviewsForWorker(_workerId);
      if (!mounted) return;
      setState(() {
        _reviews = items;
        _loadingReviews = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingReviews = false);
    }
  }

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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: kGreen,
              ),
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
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: kDark,
      ),
    );
  }

  double? get _averageRating {
    final ratings = _reviews
        .map((r) => int.tryParse((r['rating'] ?? '').trim()))
        .whereType<int>()
        .where((v) => v >= 1 && v <= 5)
        .toList();
    if (ratings.isNotEmpty) {
      return ratings.fold<int>(0, (s, v) => s + v) / ratings.length;
    }
    return double.tryParse((worker['rating'] ?? '').trim());
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final skills = (worker['skills'] ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final portfolio = (worker['portfolio'] ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final name = worker['name'] ?? 'Worker';
    final initials = worker['initials'] ?? initialsOf(name);
    final role = worker['role'] ?? 'Worker';
    final city = (worker['city'] ?? '').trim();
    final bio = (worker['bio'] ?? '').trim();
    final experience = (worker['experience'] ?? '').trim();
    final rateRaw = (worker['rate'] ?? worker['hourlyRate'] ?? '').trim();
    final rateNum = int.tryParse(rateRaw.replaceAll(RegExp(r'[^0-9]'), ''));
    final rateLabel = rateNum != null && rateNum > 0
        ? 'Rs. ${formatAmount(rateNum)}'
        : (rateRaw.isNotEmpty ? rateRaw : '—');
    final avgRating = _averageRating;
    final originCity = UserSession.city.trim().isNotEmpty ? UserSession.city.trim() : 'Lahore';
    final distKm = workerDistanceKm(worker: worker, originCity: originCity);

    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final saved = isWorkerSavedLocal(worker);
        final blocked = isWorkerBlockedLocal(worker);

        return Scaffold(
          backgroundColor: kSurface,
          appBar: kaamAppBar('Worker Profile', actions: [
            IconButton(
              tooltip: saved ? 'Remove from saved' : 'Save worker',
              icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, color: saved ? kGreen : kDark),
              onPressed: () => toggleSaveWorker(context, worker),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'report') {
                  await showReportUserDialog(
                    context,
                    targetId: _workerId.isNotEmpty ? _workerId : workerKeyOf(worker),
                    targetName: name,
                  );
                } else if (value == 'block') {
                  await toggleBlockWorker(context, worker);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'report', child: Text('Report worker')),
                PopupMenuItem(
                  value: 'block',
                  child: Text(
                    blocked ? 'Unblock worker' : 'Block worker',
                    style: TextStyle(color: blocked ? kGreen : const Color(0xFFD64545)),
                  ),
                ),
              ],
            ),
          ]),
          body: SafeArea(
            child: SingleChildScrollView(
              child: ResponsiveWrapper(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (blocked)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDECEC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFF2CACA)),
                        ),
                        child: Text(
                          'You have blocked this worker. Tap the menu to unblock.',
                          style: TextStyle(fontSize: 12, color: kDark),
                        ),
                      ),
                    Center(
                      child: UserAvatar(
                        imageUrl: worker['profileImageUrl'] ?? '',
                        initials: initials,
                        radius: 40,
                        showOnlineDot: (worker['isOnline'] ?? '').isNotEmpty,
                        isOnline: worker['isOnline'] == 'true',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: kDark,
                              ),
                            ),
                          ),
                          if (worker['verified'] == 'true') ...[
                            const SizedBox(width: 6),
                            const VerifiedBadge(compact: true),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Center(
                      child: Text(
                        [
                          role,
                          if (city.isNotEmpty) city,
                          if (experience.isNotEmpty) experience,
                          if (distKm != null) formatDistanceKm(distKm),
                        ].join(' • '),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: kGrey),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        statBox(worker['score'] ?? '0', 'KAAM Score'),
                        const SizedBox(width: 8),
                        statBox(worker['tasks'] ?? '0', 'Tasks Done'),
                        const SizedBox(width: 8),
                        statBox(rateLabel, 'Rate / hr'),
                      ],
                    ),
                    const SizedBox(height: 20),
                    heading('About'),
                    const SizedBox(height: 6),
                    Text(
                      bio.isEmpty ? 'No bio added yet.' : bio,
                      style: TextStyle(fontSize: 13, color: kGrey, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    heading('Skills'),
                    const SizedBox(height: 8),
                    if (skills.isEmpty)
                      Text('No skills listed.', style: TextStyle(fontSize: 12, color: kGrey))
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: skills.map((s) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: kLightGreen,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              s,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: kGreen,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    if ((worker['portfolioUrls'] ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 16),
                      heading('Portfolio Samples'),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 100,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: (worker['portfolioUrls'] ?? '').split(',').where((u) => u.trim().isNotEmpty).length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final url = (worker['portfolioUrls'] ?? '').split(',').where((u) => u.trim().isNotEmpty).toList()[i].trim();
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(url, width: 130, height: 100, fit: BoxFit.cover),
                            );
                          },
                        ),
                      ),
                    ] else if (portfolio.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      heading('Portfolio'),
                      const SizedBox(height: 8),
                      ...portfolio.map(
                        (item) => Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: kBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.work_outline, size: 18, color: kGreen),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: heading('Reviews')),
                        if (avgRating != null)
                          Text(
                            _reviews.isNotEmpty
                                ? '${avgRating.toStringAsFixed(1)} ★ (${_reviews.length})'
                                : '${avgRating.toStringAsFixed(1)} ★${(worker['reviewCount'] ?? '').isNotEmpty ? ' (${worker['reviewCount']})' : ''}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_loadingReviews)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_reviews.isEmpty)
                      Text('No reviews yet.', style: TextStyle(fontSize: 12, color: kGrey))
                    else
                      ..._reviews.map((r) {
                        final rating = int.tryParse((r['rating'] ?? '').trim()) ?? 0;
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
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      r['name'] ?? 'Client',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: kDark,
                                      ),
                                    ),
                                  ),
                                  if (rating > 0)
                                    Text(
                                      '$rating ★',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFF5A623),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                r['text'] ?? '',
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
                            name: name,
                            subtitle: role,
                            otherUserId: _workerId,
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
      },
    );
  }
}
