import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import '../worker_screens/worker_sample_data.dart';
import '../client_screens/sample_data.dart';

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final pending = earnings.where((e) => e['status'] == 'Pending').toList();
    final paid = earnings.where((e) => e['status'] == 'Paid').toList();
    int sum(List<Map<String, String>> items) => items.fold<int>(0, (s, e) => s + parseAmount(e['amount'] ?? '0'));

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Payments'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Payment Summary', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 6),
                    Text('Rs. ${formatAmount(sum(paid))} paid', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('Rs. ${formatAmount(sum(pending))} pending', style: const TextStyle(color: Color(0xFF2EC48A), fontSize: 12)),
                  ]),
                ),
                const SizedBox(height: 20),
                Text('Recent Payments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 12),
                if (earnings.isEmpty)
                  Text('No payments yet.', style: TextStyle(fontSize: 13, color: kGrey))
                else
                  ...earnings.map((e) => Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder)),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e['title'] ?? '', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark)),
                            const SizedBox(height: 2),
                            Text(e['date'] ?? '', style: TextStyle(fontSize: 11, color: kGrey)),
                          ])),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('Rs. ${e['amount'] ?? ''}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kDark)),
                            const SizedBox(height: 4),
                            StatusBadge(status: (e['status'] == 'Paid') ? 'Completed' : 'In Progress'),
                          ]),
                        ]),
                      )),
                const SizedBox(height: 12),
                Text(
                  'This is a payment summary only (based on earnings records). '
                  'No real money is collected or paid out by this screen. '
                  'For actual payment processing/payouts, integrate a verified payment provider and secure server-side confirmation.',
                  style: TextStyle(fontSize: 11, color: kGrey, height: 1.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
