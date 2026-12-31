import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'payment_receipt_screen.dart';
import 'sample_data.dart';

class PaymentsScreen extends StatefulWidget {
  final String? initialJobId;
  final String? initialTaskTitle;

  const PaymentsScreen({super.key, this.initialJobId, this.initialTaskTitle});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 2, vsync: this);
  bool _busy = false;

  static const _methods = [
    ('stripe', 'Card (Stripe)'),
    ('jazzcash', 'JazzCash'),
    ('easypaisa', 'Easypaisa'),
    ('bank_transfer', 'Bank Transfer'),
    ('cash_on_completion', 'Cash on Completion'),
  ];

  @override
  void initState() {
    super.initState();
    final jid = widget.initialJobId?.trim() ?? '';
    if (jid.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openInitiatePaymentDialog(
            preselectedJobId: jid,
            preselectedTitle: widget.initialTaskTitle ?? 'Selected Job',
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _formatDate(dynamic v) {
    if (v is! num || v <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(v.toInt()).toLocal();
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  String _methodLabel(String raw) {
    for (final (key, label) in _methods) {
      if (key == raw.toLowerCase()) return label;
    }
    return raw.isEmpty ? 'Payment' : raw;
  }

  Widget _statusPill(String status) {
    final s = status.toLowerCase();
    Color bg;
    Color fg;
    if (s == 'paid' || s == 'resolved' || s == 'refunded') {
      bg = kLightGreen;
      fg = kGreen;
    } else if (s == 'rejected') {
      bg = const Color(0xFFFDECEC);
      fg = const Color(0xFFD64545);
    } else {
      bg = const Color(0xFFFFF4E0);
      fg = const Color(0xFFB7791F);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Future<void> _openInitiatePaymentDialog({String? preselectedJobId, String? preselectedTitle}) async {
    if (_busy) return;
    final eligible = myTasks.where((t) {
      final s = (t['status'] ?? '').toLowerCase();
      final jid = (t['jobId'] ?? '').trim();
      return jid.isNotEmpty && (s == 'in progress' || s == 'assigned' || s == 'completionrequested' || s == 'completed');
    }).toList();

    String? selectedJobId = preselectedJobId ??
        (eligible.isNotEmpty ? (eligible.first['jobId'] ?? '').trim() : null);
    String selectedMethod = 'stripe';

    if (selectedJobId == null || selectedJobId.isEmpty) {
      showAppToast(context, 'Accept an offer first to initiate payment for a job.');
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Initiate Payment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (preselectedJobId != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Job: ${preselectedTitle ?? preselectedJobId}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  )
                else if (eligible.isNotEmpty) ...[
                  const Text('Select Job', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: selectedJobId,
                    isExpanded: true,
                    decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                    items: eligible
                        .map((t) => DropdownMenuItem(
                              value: (t['jobId'] ?? '').trim(),
                              child: Text(t['title'] ?? 'Job', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => selectedJobId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                const Text('Payment Method', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedMethod,
                  isExpanded: true,
                  decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                  items: _methods
                      .map((m) => DropdownMenuItem(value: m.$1, child: Text(m.$2, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedMethod = v);
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'Note: Payments stay unverified until confirmed by the live payment gateway or admin. Amount is pulled securely from the job record.',
                  style: TextStyle(fontSize: 11, color: kGrey, height: 1.35),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue')),
          ],
        ),
      ),
    );

    if (ok != true || !mounted || selectedJobId == null) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.initiatePayment(
        jobId: selectedJobId!,
        method: selectedMethod,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['message'] ?? (res['ok'] == true ? 'Payment record created.' : 'Could not initiate payment.')).toString(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRefundDialog(Map<String, dynamic> payment) async {
    if (_busy) return;
    const reasons = [
      'Job cancelled before completion',
      'Worker did not show up',
      'Incomplete or unsatisfactory work',
      'Duplicate or incorrect payment',
      'Other',
    ];
    String selectedReason = reasons.first;
    final detailsCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Request Refund'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${payment['taskTitle']} · Rs. ${payment['amount']}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedReason,
                  isExpanded: true,
                  decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                  items: reasons
                      .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedReason = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: detailsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit Request')),
          ],
        ),
      ),
    );
    final details = detailsCtrl.text.trim();
    detailsCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await DatabaseService.instance.requestRefund(
        paymentId: (payment['paymentId'] ?? '').toString(),
        reason: selectedReason,
        details: details,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (res['message'] ?? (res['ok'] == true ? 'Refund requested.' : 'Could not request refund.')).toString(),
          ),
        ),
      );
      if (res['ok'] == true) {
        _tabController.animateTo(1);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _summaryCard(List<Map<String, dynamic>> payments) {
    double paidTotal = 0;
    double pendingTotal = 0;
    double refundedTotal = 0;
    for (final p in payments) {
      final val = (p['amountValue'] is num)
          ? (p['amountValue'] as num).toDouble()
          : (double.tryParse((p['amount'] ?? '').toString().replaceAll(',', '')) ?? 0);
      final s = (p['status'] ?? '').toString().toLowerCase();
      if (s == 'paid' && p['verified'] == true) {
        paidTotal += val;
      } else if (s == 'refunded') {
        refundedTotal += val;
      } else {
        pendingTotal += val;
      }
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Payment Summary', style: TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 6),
          Text(
            'Rs. ${formatAmount(paidTotal.round())}',
            style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const Text('Total Verified Paid', style: TextStyle(color: Color(0xFF2EC48A), fontSize: 12)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Pending', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    Text(
                      'Rs. ${formatAmount(pendingTotal.round())}',
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Refunded', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    Text(
                      'Rs. ${formatAmount(refundedTotal.round())}',
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentsTab() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseService.instance.watchMyPayments(),
      builder: (context, snap) {
        final loading = snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final payments = snap.data ?? const [];
        return SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _summaryCard(payments),
                const SizedBox(height: 14),
                PrimaryButton(
                  text: _busy ? 'Processing...' : '+ Initiate Payment for a Job',
                  onPressed: _busy ? null : () => _openInitiatePaymentDialog(),
                ),
                const SizedBox(height: 20),
                Text('Payment History', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 12),
                if (loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (payments.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                      color: kCard,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No payment records yet.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                        const SizedBox(height: 6),
                        Text(
                          'Real payment records and digital receipts appear here after you initiate a payment. No dummy payment data is shown.',
                          style: TextStyle(fontSize: 12, color: kGrey, height: 1.45),
                        ),
                      ],
                    ),
                  )
                else
                  ...payments.map((p) {
                    final status = (p['status'] ?? 'Pending Verification').toString();
                    final refundStatus = (p['refundStatus'] ?? 'none').toString();
                    final canRefund = status.toLowerCase() != 'refunded' &&
                        (refundStatus == 'none' || refundStatus == 'rejected');
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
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
                                  (p['taskTitle'] ?? 'Task').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                                ),
                              ),
                              _statusPill(status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Rs. ${p['amount']} · ${_methodLabel((p['method'] ?? '').toString())} · ${_formatDate(p['createdAt'])}',
                            style: TextStyle(fontSize: 12, color: kGrey),
                          ),
                          if ((p['receiptNumber'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Receipt: ${p['receiptNumber']}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kGreen),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              SmallButton(
                                text: 'View Receipt',
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => PaymentReceiptScreen(payment: p)),
                                ),
                              ),
                              if (canRefund)
                                SmallButton(
                                  text: 'Request Refund',
                                  onPressed: _busy ? null : () => _openRefundDialog(p),
                                )
                              else if (refundStatus != 'none')
                                Text(
                                  'Refund: $refundStatus',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFB7791F)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRefundsTab() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: DatabaseService.instance.watchMyRefundRequests(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final refunds = snap.data ?? const [];
        if (refunds.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long_outlined, size: 48, color: kGrey),
                  const SizedBox(height: 10),
                  Text('No refund requests yet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kDark)),
                  const SizedBox(height: 4),
                  Text(
                    'Need a cancellation or refund? Tap "Request Refund" on any payment record.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: kGrey),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: refunds.length,
          itemBuilder: (context, i) {
            final r = refunds[i];
            final resolution = (r['resolution'] ?? '').toString().trim();
            final details = (r['details'] ?? '').toString().trim();
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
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
                          (r['taskTitle'] ?? 'Refund Request').toString(),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
                        ),
                      ),
                      _statusPill((r['status'] ?? 'open').toString()),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Rs. ${r['amount']} · ${_formatDate(r['createdAt'])}',
                    style: TextStyle(fontSize: 12, color: kGrey),
                  ),
                  const SizedBox(height: 6),
                  Text('Reason: ${r['reason']}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(details, style: TextStyle(fontSize: 12, color: kGrey)),
                  ],
                  if (resolution.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: kLightGreen.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('Resolution: $resolution', style: TextStyle(fontSize: 12, color: kDark)),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: AppBar(
        backgroundColor: kSurface,
        elevation: 0,
        title: Text('Payments & Refunds', style: TextStyle(color: kDark, fontSize: 18, fontWeight: FontWeight.w700)),
        iconTheme: IconThemeData(color: kDark),
        bottom: TabBar(
          controller: _tabController,
          labelColor: kGreen,
          unselectedLabelColor: kGrey,
          indicatorColor: kGreen,
          tabs: const [
            Tab(text: 'Payments'),
            Tab(text: 'Refunds'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildPaymentsTab(),
            _buildRefundsTab(),
          ],
        ),
      ),
    );
  }
}
