import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_profile_screen.dart';

class WorkerComparisonScreen extends StatelessWidget {
  final List<Map<String, String>> workers;

  const WorkerComparisonScreen({super.key, required this.workers});

  String _val(Map<String, String> w, String key, {String fallback = '—'}) {
    final v = (w[key] ?? '').trim();
    return v.isEmpty ? fallback : v;
  }

  String _rateLabel(Map<String, String> w) {
    final raw = (w['rate'] ?? w['hourlyRate'] ?? '').trim();
    if (raw.isEmpty) return '—';
    final numeric = int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numeric != null && numeric > 0) return 'Rs. ${formatAmount(numeric)}';
    return raw;
  }

  String _ratingLabel(Map<String, String> w) {
    final r = (w['rating'] ?? '').trim();
    final cnt = (w['reviewCount'] ?? '').trim();
    if (r.isEmpty) return '—';
    return cnt.isEmpty ? '$r ★' : '$r ★ ($cnt)';
  }

  Widget _compareRow(String label, List<String> values, {bool highlight = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: BoxDecoration(
        color: highlight ? kLightGreen.withValues(alpha: 0.45) : kCard,
        border: Border(bottom: BorderSide(color: kBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kGrey),
            ),
          ),
          ...values.map(
            (v) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  v,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark),
                ),
              ),
            ),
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
      appBar: kaamAppBar('Compare Workers'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text(
                  'Comparing ${workers.length} workers side by side',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      // Header avatars + names
                      Container(
                        padding: const EdgeInsets.all(10),
                        color: kLightGreen,
                        child: Row(
                          children: [
                            const SizedBox(width: 96),
                            ...workers.map(
                              (w) => Expanded(
                                child: Column(
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: kGreen,
                                      child: Text(
                                        w['initials'] ?? initialsOf(w['name'] ?? 'W'),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      w['name'] ?? 'Worker',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kDark),
                                    ),
                                    Text(
                                      w['role'] ?? '',
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 10, color: kGrey),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _compareRow('Rate', workers.map(_rateLabel).toList(), highlight: true),
                      _compareRow('Rating', workers.map(_ratingLabel).toList()),
                      _compareRow('KAAM Score', workers.map((w) => _val(w, 'score', fallback: '0')).toList(), highlight: true),
                      _compareRow('Tasks Done', workers.map((w) => _val(w, 'tasks', fallback: '0')).toList()),
                      _compareRow('Experience', workers.map((w) => _val(w, 'experience')).toList(), highlight: true),
                      _compareRow('City', workers.map((w) => _val(w, 'city')).toList()),
                      _compareRow('Skills', workers.map((w) => _val(w, 'skills')).toList(), highlight: true),
                      _compareRow('Portfolio', workers.map((w) => _val(w, 'portfolio')).toList()),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text('Quick Actions', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 10),
                ...workers.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlineGreenButton(
                      text: 'Open ${w['name'] ?? 'Worker'} Profile',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => WorkerProfileScreen(worker: w)),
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
