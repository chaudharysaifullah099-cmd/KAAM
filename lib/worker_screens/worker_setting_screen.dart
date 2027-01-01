import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/logout.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../theme/theme_controller.dart';
import '../widgets/widgets.dart';
import 'worker_edit_profile_screen.dart';
import 'worker_portfolio_screen.dart';

class WorkerSettingsScreen extends StatefulWidget {
  const WorkerSettingsScreen({super.key});

  @override
  State<WorkerSettingsScreen> createState() => _WorkerSettingsScreenState();
}

class _WorkerSettingsScreenState extends State<WorkerSettingsScreen> {
  static const _allDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  bool get pushNotifications => appState.toggles['pushNotifications']!;
  bool get nearbyAlerts => appState.toggles['nearbyAlerts']!;
  String get language => appState.language;

  late bool _isOnline = UserSession.isOnline;
  late final Set<String> _workingDays = ((UserSession.availability['days'] is List)
          ? (UserSession.availability['days'] as List).map((e) => e.toString())
          : _allDays.take(6))
      .toSet();
  late String _startTime = (UserSession.availability['startTime'] ?? '09:00').toString();
  late String _endTime = (UserSession.availability['endTime'] ?? '18:00').toString();

  Future<void> _saveAvailability() async {
    final map = <String, dynamic>{
      'days': _workingDays.toList(),
      'startTime': _startTime,
      'endTime': _endTime,
      'note': (UserSession.availability['note'] ?? '').toString(),
    };
    await DatabaseService.instance.saveAvailability(
      isOnline: _isOnline,
      availability: map,
    );
  }

  Future<void> _pickTime({required bool isStart}) async {
    final current = isStart ? _startTime : _endTime;
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 9) : 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (isStart) {
        _startTime = formatted;
      } else {
        _endTime = formatted;
      }
    });
    await _saveAvailability();
  }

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
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kGrey),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Settings & Availability'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading('AVAILABILITY'),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Available for work (Online)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kDark)),
                        subtitle: Text(
                          _isOnline ? 'Clients can see you as online' : 'You appear offline to clients',
                          style: TextStyle(fontSize: 11, color: kGrey),
                        ),
                        value: _isOnline,
                        activeThumbColor: kGreen,
                        onChanged: (v) async {
                          setState(() => _isOnline = v);
                          await _saveAvailability();
                        },
                      ),
                      const Divider(height: 16),
                      Text('Working Days', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _allDays.map((d) {
                          return SelectChip(
                            label: d,
                            selected: _workingDays.contains(d),
                            onTap: () async {
                              setState(() {
                                if (!_workingDays.add(d)) _workingDays.remove(d);
                              });
                              await _saveAvailability();
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pickTime(isStart: true),
                              icon: const Icon(Icons.schedule, size: 16),
                              label: Text('From $_startTime', style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pickTime(isStart: false),
                              icon: const Icon(Icons.schedule, size: 16),
                              label: Text('To $_endTime', style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                heading('ACCOUNT'),
                MenuTile(
                  icon: Icons.person_outline,
                  label: 'Edit Profile',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const WorkerEditProfileScreen()),
                  ),
                ),
                MenuTile(
                  icon: Icons.collections_outlined,
                  label: 'Manage Portfolio',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const WorkerPortfolioScreen()),
                  ),
                ),
                heading('NOTIFICATIONS'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Push notifications', style: TextStyle(fontSize: 14, color: kDark)),
                  value: pushNotifications,
                  activeThumbColor: kGreen,
                  onChanged: (v) => setState(() {
                    appState.toggles['pushNotifications'] = v;
                    appState.markChanged();
                    DatabaseService.instance.saveSettings();
                  }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Nearby task alerts', style: TextStyle(fontSize: 14, color: kDark)),
                  value: nearbyAlerts,
                  activeThumbColor: kGreen,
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
                    secondary: const Icon(Icons.dark_mode_outlined, size: 20, color: kGreen),
                    title: Text('Dark mode', style: TextStyle(fontSize: 14, color: kDark)),
                    subtitle: Text('Use a dark colour theme', style: TextStyle(fontSize: 11, color: kGrey)),
                    value: ThemeController.instance.isDark,
                    activeThumbColor: kGreen,
                    onChanged: (v) => ThemeController.instance.setDark(v),
                  ),
                ),
                MenuTile(
                  icon: Icons.language,
                  label: 'Language',
                  trailing: Text(language, style: TextStyle(fontSize: 12, color: kGrey)),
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
