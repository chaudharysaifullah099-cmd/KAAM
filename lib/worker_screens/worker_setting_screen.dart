import 'package:flutter/material.dart';

import '../client_screens/logout.dart';
import '../widgets/widgets.dart';
import 'worker_edit_profile_screen.dart';

class WorkerSettingsScreen extends StatefulWidget {
  const WorkerSettingsScreen({super.key});

  @override
  State<WorkerSettingsScreen> createState() => _WorkerSettingsScreenState();
}

class _WorkerSettingsScreenState extends State<WorkerSettingsScreen> {
  bool pushNotifications = true;
  bool nearbyAlerts = true;
  String language = 'English';

  Future<void> chooseLanguage() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Language'),
        children: ['English', 'Urdu'].map((l) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, l),
            child: Text(l),
          );
        }).toList(),
      ),
    );

    if (selected != null && mounted) {
      setState(() => language = selected);
    }
  }

  Widget heading(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 12, fontWeight: FontWeight.w700, color: kGrey),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: kaamAppBar('Settings'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading('ACCOUNT'),
                MenuTile(
                  icon: Icons.person_outline,
                  label: 'Edit Profile',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const WorkerEditProfileScreen()),
                  ),
                ),
                heading('NOTIFICATIONS'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Push notifications',
                      style: TextStyle(fontSize: 14, color: kDark)),
                  value: pushNotifications,
                  onChanged: (v) => setState(() => pushNotifications = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nearby task alerts',
                      style: TextStyle(fontSize: 14, color: kDark)),
                  value: nearbyAlerts,
                  onChanged: (v) => setState(() => nearbyAlerts = v),
                ),
                heading('PREFERENCES'),
                MenuTile(
                  icon: Icons.language,
                  label: 'Language',
                  trailing: Text(language,
                      style: const TextStyle(fontSize: 12, color: kGrey)),
                  onTap: chooseLanguage,
                ),
                heading('ABOUT'),
                MenuTile(
                  icon: Icons.info_outline,
                  label: 'About KAAM',
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'KAAM',
                    applicationVersion: '1.0.0',
                    children: const [
                      Text('Small Tasks. Real Opportunities.'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                MenuTile(
                  icon: Icons.logout,
                  label: 'Log out',
                  danger: true,
                  onTap: () => confirmLogout(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}