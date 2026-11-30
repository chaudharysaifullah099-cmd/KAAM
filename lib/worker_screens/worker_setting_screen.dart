import 'package:flutter/material.dart';

import '../client_screens/logout.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../theme/theme_controller.dart';
import '../widgets/widgets.dart';
import 'worker_edit_profile_screen.dart';

class WorkerSettingsScreen extends StatefulWidget {
  const WorkerSettingsScreen({super.key});

  @override
  State<WorkerSettingsScreen> createState() => _WorkerSettingsScreenState();
}

class _WorkerSettingsScreenState extends State<WorkerSettingsScreen> {
  bool get pushNotifications => appState.toggles['pushNotifications']!;
  bool get nearbyAlerts => appState.toggles['nearbyAlerts']!;
  String get language => appState.language;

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
      setState(() {
        appState.language = selected;
        appState.markChanged();
        DatabaseService.instance.saveSettings();
      });
    }
  }

  Widget heading(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w700, color: kGrey),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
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
                  title: Text('Push notifications',
                      style: TextStyle(fontSize: 14, color: kDark)),
                  value: pushNotifications,
                  onChanged: (v) => setState(() {
                    appState.toggles['pushNotifications'] = v;
                    appState.markChanged();
                    DatabaseService.instance.saveSettings();
                  }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Nearby task alerts',
                      style: TextStyle(fontSize: 14, color: kDark)),
                  value: nearbyAlerts,
                  onChanged: (v) => setState(() {
                    appState.toggles['nearbyAlerts'] = v;
                    appState.markChanged();
                    DatabaseService.instance.saveSettings();
                  }),
                ),
                heading('PREFERENCES'),
                AnimatedBuilder(
                  animation: ThemeController.instance,
                  builder: (context, _) => SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.dark_mode_outlined,
                        size: 20, color: kGreen),
                    title: Text('Dark mode',
                        style: TextStyle(fontSize: 14, color: kDark)),
                    subtitle: Text('Use a dark colour theme',
                        style: TextStyle(fontSize: 11, color: kGrey)),
                    value: ThemeController.instance.isDark,
                    onChanged: (v) => ThemeController.instance.setDark(v),
                  ),
                ),
                MenuTile(
                  icon: Icons.language,
                  label: 'Language',
                  trailing: Text(language,
                      style: TextStyle(fontSize: 12, color: kGrey)),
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