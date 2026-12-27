import 'package:flutter/material.dart';

import '../widgets/widgets.dart';

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);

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
                  child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Payment Summary', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    SizedBox(height: 6),
                    Text('No verified payments yet', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text('Real payment records will appear only after verified processing.', style: TextStyle(color: Color(0xFF2EC48A), fontSize: 12)),
                  ]),
                ),
                const SizedBox(height: 20),
                Text('Recent Payments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder), color: kCard),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('No verified payments yet.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                    const SizedBox(height: 6),
                    Text(
                      'This screen does not show dummy payment data. KAAM does not currently process real in-app payments or payouts in this build.',
                      style: TextStyle(fontSize: 12, color: kGrey, height: 1.45),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Text(
                  'Completed jobs are tracked separately from payments. A payment should only be marked verified when a real authorized payment record exists.',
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
