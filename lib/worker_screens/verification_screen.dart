import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  // Sample data. This will come from Firebase later.
  final Map<String, String> skills = {
    'Design': 'Verified',
    'IT Support': 'Verified',
    'Writing': 'Verified',
    'Tutoring': 'Verified',
    'Video Editing': 'Verified',
    'Data Entry': 'Verified',
    'Delivery': 'Not verified',
    'Repairs': 'Not verified',
  };

  void request(String skill) {
    setState(() {
      skills[skill] = 'Pending';
      appState.verificationStatus = 'Pending';
      appState.markChanged();
    });
    DatabaseService.instance.saveVerificationStatus('Pending');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Verification requested for $skill')),
    );
  }

  Widget statusLabel(String status) {
    Color bg = const Color(0xFFEEF1F4);
    Color fg = const Color(0xFF5B6B78);

    if (status == 'Verified') {
      bg = kLightGreen;
      fg = kGreen;
    } else if (status == 'Pending') {
      bg = const Color(0xFFFFF1DC);
      fg = const Color(0xFFC77700);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Verification'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              children: skills.entries.map((entry) {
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
                        child: Text(
                          entry.key,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: kDark),
                        ),
                      ),
                      const SizedBox(width: 8),
                      statusLabel(entry.value),
                      if (entry.value == 'Not verified') ...[
                        const SizedBox(width: 8),
                        SmallButton(
                          text: 'Request',
                          onPressed: () => request(entry.key),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}