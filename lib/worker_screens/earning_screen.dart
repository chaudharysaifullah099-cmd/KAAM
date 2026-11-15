import 'package:flutter/material.dart';

import '../client_screens/sample_data.dart' show formatAmount;
import '../widgets/widgets.dart';
import 'worker_sample_data.dart';

class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  int total(String status) => sampleEarnings
      .where((e) => e['status'] == status)
      .fold<int>(0, (sum, e) => sum + parseAmount(e['amount']!));

  Widget statusChip(String status) {
    final paid = status == 'Paid';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: paid ? kLightGreen : const Color(0xFFFFF1DC),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: paid ? kGreen : const Color(0xFFC77700),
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
        child: SingleChildScrollView(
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
                        'Total Earned',
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Rs. ${formatAmount(total('Paid'))}',
                        style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Colors.white),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Pending: Rs. ${formatAmount(total('Pending'))}',
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF2EC48A)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'History',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 12),
                ...sampleEarnings.map((e) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e['title']!,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: kDark),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                e['date']!,
                                style: TextStyle(
                                    fontSize: 11, color: kGrey),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Rs. ${e['amount']}',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: kDark),
                            ),
                            const SizedBox(height: 4),
                            statusChip(e['status']!),
                          ],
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
    );
  }
}