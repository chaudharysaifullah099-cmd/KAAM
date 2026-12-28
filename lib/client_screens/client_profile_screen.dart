import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'edit_profile_screen.dart';
import 'logout.dart';
import 'my_task_screen.dart';
import 'notification_screen.dart';
import 'sample_data.dart';
import 'settings_screen.dart';

class ClientProfileScreen extends StatelessWidget {
  const ClientProfileScreen({super.key});

  void open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Profile'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: kNavy,
                  child: Text(
                    currentInitials,
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: Colors.white),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  currentName,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 2),
                Text(
                  'Client',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 24),
                MenuTile(
                  icon: Icons.edit_outlined,
                  label: 'Edit Profile',
                  onTap: () => open(context, const EditProfileScreen()),
                ),
                MenuTile(
                  icon: Icons.work_outline,
                  label: 'My Tasks',
                  onTap: () => open(context, const MyTasksScreen()),
                ),
                MenuTile(
                  icon: Icons.notifications_none,
                  label: 'Notifications',
                  onTap: () => open(context, const NotificationsScreen()),
                ),
                MenuTile(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap: () => open(context, const SettingsScreen()),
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