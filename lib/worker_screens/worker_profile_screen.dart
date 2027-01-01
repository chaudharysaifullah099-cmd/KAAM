import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/logout.dart';
import '../client_screens/sample_data.dart' show formatAmount;
import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'earning_screen.dart';
import 'my_job_screen.dart';
import 'verification_screen.dart';
import 'worker_edit_profile_screen.dart';
import 'worker_portfolio_screen.dart';
import 'worker_setting_screen.dart';

class WorkerMyProfileScreen extends StatefulWidget {
  const WorkerMyProfileScreen({super.key});

  @override
  State<WorkerMyProfileScreen> createState() => _WorkerMyProfileScreenState();
}

class _WorkerMyProfileScreenState extends State<WorkerMyProfileScreen> {
  bool _loading = true;
  int _completed = 0;
  int _active = 0;
  List<Map<String, String>> _reviews = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await DatabaseService.instance.syncCurrentUser();
      final jobs = UserSession.canAccessWorkerPortal
          ? await DatabaseService.instance.getMyJobs()
          : const <Map<String, String>>[];
      String uid = '';
      try {
        uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      } catch (_) {}
      final reviews = uid.isEmpty
          ? const <Map<String, String>>[]
          : await DatabaseService.instance.getReviewsForWorker(uid);
      if (!mounted) return;
      int completed = 0;
      int active = 0;
      for (final j in jobs) {
        final s = (j['status'] ?? '').trim().toLowerCase().replaceAll(' ', '').replaceAll('_', '');
        if (s == 'completed') completed++;
        if (s == 'assigned' || s == 'inprogress' || s == 'completionrequested') active++;
      }
      setState(() {
        _completed = completed;
        _active = active;
        _reviews = reviews;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen)).then((_) {
      if (mounted) _load();
    });
  }

  String get _name => UserSession.name.trim().isEmpty ? 'Worker' : UserSession.name.trim();
  String get _initials {
    final parts = _name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'W';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  List<String> get _skills => UserSession.skills.toList();
  List<String> get _categories => UserSession.serviceCategories.toList();
  List<Map<String, String>> get _portfolio => UserSession.portfolioItems;

  double? get _averageRating {
    final ratings = _reviews
        .map((r) => int.tryParse((r['rating'] ?? '').trim()))
        .whereType<int>()
        .where((v) => v >= 1 && v <= 5)
        .toList();
    if (ratings.isEmpty) return null;
    final total = ratings.fold<int>(0, (sum, v) => sum + v);
    return total / ratings.length;
  }

  Map<int, int> get _ratingDistribution {
    final map = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    for (final r in _reviews) {
      final v = int.tryParse((r['rating'] ?? '').trim());
      if (v != null && v >= 1 && v <= 5) map[v] = (map[v] ?? 0) + 1;
    }
    return map;
  }

  String get _verificationLabel {
    if (UserSession.isAccountSuspended) return 'Suspended';
    final s = UserSession.workerApprovalStatus.trim().toLowerCase();
    if (s == 'approved' || s == 'verified') return 'Verified';
    if (s == 'pending') return 'Pending Review';
    if (s == 'rejected') return 'Rejected';
    return 'Not Verified';
  }

  Color get _verificationColor {
    if (UserSession.isAccountSuspended) return const Color(0xFFD64545);
    final s = UserSession.workerApprovalStatus.trim().toLowerCase();
    if (s == 'approved' || s == 'verified') return kGreen;
    if (s == 'pending') return const Color(0xFFC77700);
    if (s == 'rejected') return const Color(0xFFD64545);
    return kGrey;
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
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: kGrey)),
          ],
        ),
      ),
    );
  }

  Widget heading(String text) {
    return Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final city = UserSession.city.trim();
    final bio = UserSession.bio.trim();
    final exp = UserSession.experience.trim();
    final rateNum = int.tryParse(UserSession.hourlyRate.replaceAll(RegExp(r'[^0-9]'), ''));
    final rateText = (rateNum != null && rateNum > 0) ? 'Rs. ${formatAmount(rateNum)}/hr' : '—';
    final avgRating = _averageRating;
    final dist = _ratingDistribution;
    final isApproved = UserSession.isWorkerApproved && !UserSession.isAccountSuspended;
    final canPortal = UserSession.canAccessWorkerPortal;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Profile'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: UserAvatar(
                      imageUrl: UserSession.profileImageUrl,
                      initials: _initials,
                      radius: 42,
                      showOnlineDot: true,
                      isOnline: UserSession.isOnline,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            _name,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
                          ),
                        ),
                        if (isApproved) ...[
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
                        'Worker',
                        if (city.isNotEmpty) city,
                        if (exp.isNotEmpty) exp,
                        if (UserSession.workPreference.trim().isNotEmpty) UserSession.workPreference.trim(),
                      ].join(' • '),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: kGrey),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        if (isApproved)
                          const VerifiedBadge(label: 'Verified Worker')
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: _verificationColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _verificationLabel,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _verificationColor),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (UserSession.isOnline ? const Color(0xFF22C55E) : kGrey).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            UserSession.isOnline ? 'Online' : 'Offline',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: UserSession.isOnline ? const Color(0xFF15803D) : kGrey,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      statBox(_loading ? '...' : '$_completed', 'Completed'),
                      const SizedBox(width: 8),
                      statBox(_loading ? '...' : '$_active', 'Active'),
                      const SizedBox(width: 8),
                      statBox(rateText, 'Rate'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Task counts are based on genuine verified jobs assigned to you.', style: TextStyle(fontSize: 11, color: kGrey)),
                  if (bio.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    heading('About'),
                    const SizedBox(height: 6),
                    Text(bio, style: TextStyle(fontSize: 13, color: kGrey, height: 1.45)),
                  ],
                  if (_categories.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    heading('Service Categories'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.map((c) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: kBorder),
                          ),
                          child: Text(c, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kDark)),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 18),
                  heading('Skills'),
                  const SizedBox(height: 8),
                  if (_skills.isEmpty)
                    Text('No skills added yet.', style: TextStyle(fontSize: 12, color: kGrey))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _skills.map((s) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(20)),
                          child: Text(s, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: kGreen)),
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: heading('Portfolio (${_portfolio.length})')),
                      TextButton(
                        onPressed: () => open(context, const WorkerPortfolioScreen()),
                        child: const Text('Manage'),
                      ),
                    ],
                  ),
                  if (_portfolio.isEmpty)
                    Text('No portfolio samples yet. Add previous work photos to attract clients.', style: TextStyle(fontSize: 12, color: kGrey))
                  else
                    SizedBox(
                      height: 108,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _portfolio.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, i) {
                          final item = _portfolio[i];
                          final url = (item['imageUrl'] ?? '').trim();
                          return GestureDetector(
                            onTap: () => open(context, const WorkerPortfolioScreen()),
                            child: SizedBox(
                              width: 130,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: url.isNotEmpty
                                          ? Image.network(
                                              url,
                                              width: 130,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Container(
                                                color: kLightGreen,
                                                alignment: Alignment.center,
                                                child: const Icon(Icons.image_outlined, color: kGreen),
                                              ),
                                            )
                                          : Container(
                                              color: kLightGreen,
                                              alignment: Alignment.center,
                                              child: const Icon(Icons.image_outlined, color: kGreen),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item['title'] ?? 'Sample',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kDark),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: heading('Ratings & Reviews')),
                      if (avgRating != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star, size: 16, color: Color(0xFFF5A623)),
                            const SizedBox(width: 4),
                            Text(
                              '${avgRating.toStringAsFixed(1)} (${_reviews.length})',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kDark),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_reviews.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kBorder),
                      ),
                      child: Column(
                        children: [5, 4, 3, 2, 1].map((star) {
                          final count = dist[star] ?? 0;
                          final ratio = _reviews.isEmpty ? 0.0 : count / _reviews.length;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                SizedBox(width: 24, child: Text('$star★', style: TextStyle(fontSize: 11, color: kDark, fontWeight: FontWeight.w600))),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: ratio,
                                      minHeight: 7,
                                      backgroundColor: kBorder.withValues(alpha: 0.4),
                                      color: const Color(0xFFF5A623),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(width: 20, child: Text('$count', textAlign: TextAlign.end, style: TextStyle(fontSize: 11, color: kGrey))),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  if (_reviews.isEmpty)
                    Text('No reviews yet.', style: TextStyle(fontSize: 12, color: kGrey))
                  else
                    ..._reviews.map((r) {
                      final rating = int.tryParse((r['rating'] ?? '').trim()) ?? 0;
                      final taskTitle = (r['task'] ?? '').trim();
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
                                    (r['name'] ?? 'Client').trim().isEmpty ? 'Client' : r['name']!.trim(),
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark),
                                  ),
                                ),
                                if (rating > 0)
                                  Text(
                                    '$rating ★',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFF5A623)),
                                  ),
                              ],
                            ),
                            if (taskTitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(taskTitle, style: TextStyle(fontSize: 11, color: kGrey)),
                            ],
                            const SizedBox(height: 4),
                            Text(r['text'] ?? '', style: TextStyle(fontSize: 12, color: kGrey)),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  MenuTile(icon: Icons.edit_outlined, label: 'Edit Profile', onTap: () => open(context, const WorkerEditProfileScreen())),
                  MenuTile(icon: Icons.collections_outlined, label: 'Portfolio', onTap: () => open(context, const WorkerPortfolioScreen())),
                  if (canPortal) ...[
                    MenuTile(icon: Icons.work_outline, label: 'My Jobs', onTap: () => open(context, const MyJobsScreen())),
                    MenuTile(icon: Icons.payments_outlined, label: 'Earnings & Wallet', onTap: () => open(context, const EarningsScreen())),
                  ],
                  MenuTile(icon: Icons.verified_user_outlined, label: 'Verification', onTap: () => open(context, const VerificationScreen())),
                  MenuTile(icon: Icons.settings_outlined, label: 'Settings & Availability', onTap: () => open(context, const WorkerSettingsScreen())),
                  const SizedBox(height: 8),
                  MenuTile(icon: Icons.logout, label: 'Log out', danger: true, onTap: () => confirmLogout(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
