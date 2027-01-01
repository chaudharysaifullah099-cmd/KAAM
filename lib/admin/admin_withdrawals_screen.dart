import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'admin_service.dart';

class AdminWithdrawalsScreen extends StatefulWidget {
  const AdminWithdrawalsScreen({super.key});

  @override
  State<AdminWithdrawalsScreen> createState() => _AdminWithdrawalsScreenState();
}

class _AdminWithdrawalsScreenState extends State<AdminWithdrawalsScreen> {
  String _filter = 'pending'; // pending | reviewing | approved | paid | rejected | all
  bool _busy = false;

  Future<void> _updateStatus(String withdrawalId, String currentStatus, String nextStatus) async {
    if (_busy) return;
    final refCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final isReject = nextStatus == 'rejected';
    final isPaid = nextStatus == 'paid';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mark withdrawal as $nextStatus?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isPaid)
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(
                  labelText: 'Payout reference / transaction ID',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            if (isPaid) const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isReject ? 'Rejection reason (required)' : 'Admin note (optional)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );

    final payoutRef = refCtrl.text.trim();
    final note = noteCtrl.text.trim();
    refCtrl.dispose();
    noteCtrl.dispose();

    if (ok != true || !mounted) return;
    if (isReject && note.isEmpty) {
      showAppToast(context, 'Rejection reason is required.');
      return;
    }

    setState(() => _busy = true);
    try {
      await AdminService.instance.resolveWithdrawal(
        withdrawalId: withdrawalId,
        status: nextStatus,
        payoutRef: payoutRef,
        resolution: note,
      );
      if (mounted) showAppToast(context, 'Withdrawal marked $nextStatus.');
    } catch (e) {
      if (mounted) showAppToast(context, 'Action failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Worker Withdrawals'),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const ['pending', 'reviewing', 'approved', 'paid', 'rejected', 'all'].map((s) {
                  return ChoiceChip(
                    label: Text(s[0].toUpperCase() + s.substring(1)),
                    selected: _filter == s,
                    onSelected: (_) => setState(() => _filter = s),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: AdminService.instance.withdrawalsStream(),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(child: Text('Could not load withdrawals.\n${snap.error}', textAlign: TextAlign.center, style: TextStyle(color: kGrey)));
                  }
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final docs = snap.data!.docs.where((d) {
                    if (_filter == 'all') return true;
                    return (d.data()['status'] ?? 'pending').toString().toLowerCase() == _filter;
                  }).toList();
                  docs.sort((a, b) {
                    final ai = a.data()['createdAt'] is num ? (a.data()['createdAt'] as num).toInt() : 0;
                    final bi = b.data()['createdAt'] is num ? (b.data()['createdAt'] as num).toInt() : 0;
                    return bi.compareTo(ai);
                  });
                  if (docs.isEmpty) {
                    return Center(child: Text('No withdrawal requests in "$_filter".', style: TextStyle(color: kGrey)));
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: docs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final d = docs[i];
                      final data = d.data();
                      final status = (data['status'] ?? 'pending').toString().toLowerCase();
                      final isClosed = status == 'paid' || status == 'rejected';
                      final amount = (data['amount'] ?? '0').toString();
                      final workerName = (data['workerName'] ?? 'Worker').toString();
                      final method = (data['method'] ?? '').toString();
                      final title = (data['accountTitle'] ?? '').toString();
                      final number = (data['accountNumber'] ?? '').toString();
                      final payoutRef = (data['payoutRef'] ?? '').toString().trim();
                      final resolution = (data['resolution'] ?? '').toString().trim();
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: kCard,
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
                                    'Rs. $amount · $workerName',
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                                  ),
                                ),
                                StatusBadge(status: status[0].toUpperCase() + status.substring(1)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('$method · $title ($number)', style: TextStyle(fontSize: 12, color: kGrey)),
                            if (payoutRef.isNotEmpty)
                              Text('Ref: $payoutRef', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kGreen)),
                            if (resolution.isNotEmpty)
                              Text('Note: $resolution', style: TextStyle(fontSize: 11, color: kDark)),
                            if (!isClosed) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (status == 'pending')
                                    OutlinedButton(
                                      onPressed: _busy ? null : () => _updateStatus(d.id, status, 'reviewing'),
                                      child: const Text('Reviewing'),
                                    ),
                                  if (status == 'pending' || status == 'reviewing')
                                    OutlinedButton(
                                      onPressed: _busy ? null : () => _updateStatus(d.id, status, 'approved'),
                                      child: const Text('Approve'),
                                    ),
                                  FilledButton.tonal(
                                    onPressed: _busy ? null : () => _updateStatus(d.id, status, 'paid'),
                                    child: const Text('Mark Paid'),
                                  ),
                                  TextButton(
                                    onPressed: _busy ? null : () => _updateStatus(d.id, status, 'rejected'),
                                    child: const Text('Reject', style: TextStyle(color: Color(0xFFD64545))),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
