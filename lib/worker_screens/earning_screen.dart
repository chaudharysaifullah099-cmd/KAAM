import 'package:flutter/material.dart';

import '../client_screens/sample_data.dart' show formatAmount;
import '../database/database_service.dart';
import '../widgets/widgets.dart';

class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, String>> _earnings = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await DatabaseService.instance.getMyEarnings();
      if (!mounted) return;
      setState(() {
        _earnings = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load earnings. Please try again.';
      });
    }
  }

  int _amountValue(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9-]'), '');
    return int.tryParse(digits) ?? 0;
  }

  String _statusLabel(String raw) {
    final s = raw.trim().toLowerCase();
    if (s == 'paid' || s == 'verified' || s == 'released') return 'Verified';
    if (s == 'pending' || s == 'unverified' || s == 'processing') return 'Pending verification';
    if (s.isEmpty) return 'Pending verification';
    return raw.trim();
  }

  bool _isVerified(String raw) {
    final s = raw.trim().toLowerCase();
    return s == 'paid' || s == 'verified' || s == 'released';
  }

  int get _verifiedTotal => _earnings
      .where((e) => _isVerified(e['status'] ?? ''))
      .fold<int>(0, (sum, e) => sum + _amountValue(e['amount'] ?? ''));

  int get _pendingTotal => _earnings
      .where((e) => !_isVerified(e['status'] ?? ''))
      .fold<int>(0, (sum, e) => sum + _amountValue(e['amount'] ?? ''));

  Widget statusChip(String status) {
    final verified = _isVerified(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: verified ? kLightGreen : const Color(0xFFFFF1DC),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: verified ? kGreen : const Color(0xFFC77700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Earnings'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF132F3F),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Verified Earnings',
                          style: TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Rs. ${formatAmount(_verifiedTotal)}',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Pending verification: Rs. ${formatAmount(_pendingTotal)}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF2EC48A)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Only real payment records are shown. A payment appears as verified only when an actual verified record exists.',
                    style: TextStyle(fontSize: 11, color: kGrey, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
                  ),
                  const SizedBox(height: 12),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Column(children: [
                          Text(_error!, style: TextStyle(color: kGrey)),
                          const SizedBox(height: 10),
                          SmallButton(text: 'Retry', filled: true, onPressed: _load),
                        ]),
                      ),
                    )
                  else if (_earnings.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kBorder),
                        color: kCard,
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('No verified payments yet.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                        const SizedBox(height: 6),
                        Text(
                          'When an actual payment record is created and verified by an authorized admin workflow, it will appear here. Completed jobs do not automatically create payment records.',
                          style: TextStyle(fontSize: 12, color: kGrey, height: 1.45),
                        ),
                      ]),
                    )
                  else
                    ..._earnings.map((e) {
                      final title = (e['title'] ?? 'Task payment').trim();
                      final date = (e['date'] ?? '').trim();
                      final amount = (e['amount'] ?? '').trim();
                      final status = (e['status'] ?? '').trim();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: kBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(title.isEmpty ? 'Task payment' : title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark)),
                                  const SizedBox(height: 2),
                                  Text(date.isEmpty ? 'Date not available' : date, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: kGrey)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 0,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(amount.isEmpty ? 'Rs. 0' : (amount.toLowerCase().contains('rs') ? amount : 'Rs. $amount'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kDark)),
                                  const SizedBox(height: 4),
                                  statusChip(status),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
