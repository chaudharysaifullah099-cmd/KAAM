import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/widgets.dart';

class PaymentReceiptScreen extends StatelessWidget {
  final Map<String, dynamic> payment;

  const PaymentReceiptScreen({super.key, required this.payment});

  String _formatDate(dynamic v) {
    if (v is! num || v <= 0) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(v.toInt()).toLocal();
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$day/$month/${dt.year} · $h:$min $ampm';
  }

  String _methodLabel(String raw) {
    switch (raw.toLowerCase()) {
      case 'stripe':
        return 'Card (Stripe)';
      case 'jazzcash':
        return 'JazzCash';
      case 'easypaisa':
        return 'Easypaisa';
      case 'bank_transfer':
        return 'Bank Transfer';
      case 'cash_on_completion':
        return 'Cash on Completion';
      default:
        return raw.isEmpty ? '—' : raw;
    }
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: TextStyle(fontSize: 12, color: kGrey)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: kDark,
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
    final receiptNo = (payment['receiptNumber'] ?? '—').toString();
    final taskTitle = (payment['taskTitle'] ?? 'Task').toString();
    final workerName = (payment['workerName'] ?? 'Worker').toString();
    final amount = (payment['amount'] ?? '0').toString();
    final currency = (payment['currency'] ?? 'PKR').toString();
    final status = (payment['status'] ?? 'Pending Verification').toString();
    final refundStatus = (payment['refundStatus'] ?? 'none').toString();
    final method = _methodLabel((payment['method'] ?? '').toString());
    final gatewayRef = (payment['gatewayRef'] ?? '').toString();
    final date = _formatDate(payment['createdAt']);
    final verified = payment['verified'] == true;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Payment Receipt'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: kBorder),
                  ),
                  child: Column(
                    children: [
                      const KaamLogo(size: 40),
                      const SizedBox(height: 10),
                      Text(
                        'Digital Receipt',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        receiptNo,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kGreen),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: kLightGreen,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Text('Amount', style: TextStyle(fontSize: 11, color: kGrey)),
                            const SizedBox(height: 2),
                            Text(
                              '$currency $amount',
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: kGreen),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              verified ? 'Verified Payment' : status,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: verified ? kGreen : const Color(0xFFB7791F),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      _row('Task / Job', taskTitle, bold: true),
                      _row('Worker', workerName),
                      _row('Payment Method', method),
                      _row('Date', date),
                      _row('Status', status),
                      if (refundStatus != 'none' && refundStatus.isNotEmpty)
                        _row('Refund Status', refundStatus),
                      if (gatewayRef.isNotEmpty)
                        _row('Gateway Ref', gatewayRef),
                      _row('Payment ID', (payment['paymentId'] ?? '—').toString()),
                      const Divider(),
                      const SizedBox(height: 8),
                      Text(
                        verified
                            ? 'This receipt confirms a verified payment processed via KAAM.'
                            : 'This payment record is awaiting verified gateway or admin confirmation.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: kGrey, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  text: 'Copy Receipt Details',
                  onPressed: () {
                    final summary = [
                      'KAAM Payment Receipt',
                      'Receipt: $receiptNo',
                      'Task: $taskTitle',
                      'Worker: $workerName',
                      'Amount: $currency $amount',
                      'Method: $method',
                      'Status: $status',
                      'Date: $date',
                    ].join('\n');
                    Clipboard.setData(ClipboardData(text: summary));
                    showAppToast(context, 'Receipt copied to clipboard.');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
