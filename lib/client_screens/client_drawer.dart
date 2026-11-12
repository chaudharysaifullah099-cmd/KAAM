
import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'client_home_screen.dart';
import 'client_profile_screen.dart';
import 'my_task_screen.dart';
import 'notification_screen.dart';
import 'settings_screen.dart';

class ClientDrawer extends StatelessWidget {
  final VoidCallback onPostTask;
  final VoidCallback onLogout;

  const ClientDrawer({
    super.key,
    required this.onPostTask,
    required this.onLogout,
  });

  Widget item(
      BuildContext context,
      IconData icon,
      String label,
      void Function(NavigatorState nav) onTap, {
        bool selected = false,
        bool danger = false,
      }) {
    final color = danger
        ? const Color(0xFFD64545)
        : (selected ? kGreen : kDark);

    return ListTile(
      leading: Icon(icon, size: 22, color: color),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: color,
        ),
      ),
      selected: selected,
      selectedTileColor: kLightGreen,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      onTap: () {
        final nav = Navigator.of(context);
        nav.pop();
        onTap(nav);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentName = 'Client';
    final currentInitials = currentName[0].toUpperCase();

    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: kLightGreen,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: kDark,
                    child: Text(
                      currentInitials,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    currentName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: kDark,
                    ),
                  ),
                  const Text(
                    'Client',
                    style: TextStyle(
                      fontSize: 12,
                      color: kGrey,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  item(
                    context,
                    Icons.home_outlined,
                    'Home',
                        (nav) {
                      nav.pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const ClientHomeScreen(),
                        ),
                            (route) => false,
                      );
                    },
                    selected: true,
                  ),
                  item(
                    context,
                    Icons.work_outline,
                    'My Tasks',
                        (nav) {
                      nav.push(
                        MaterialPageRoute(
                          builder: (_) => const MyTasksScreen(),
                        ),
                      );
                    },
                  ),
                  item(
                    context,
                    Icons.add_circle_outline,
                    'Post a Task',
                        (nav) => onPostTask(),
                  ),
                  item(
                    context,
                    Icons.notifications_none,
                    'Notifications',
                        (nav) {
                      nav.push(
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      );
                    },
                  ),
                  item(
                    context,
                    Icons.person_outline,
                    'Profile',
                        (nav) {
                      nav.push(
                        MaterialPageRoute(
                          builder: (_) => const ClientProfileScreen(),
                        ),
                      );
                    },
                  ),
                  item(
                    context,
                    Icons.settings_outlined,
                    'Settings',
                        (nav) {
                      nav.push(
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 24),
                  item(
                    context,
                    Icons.logout,
                    'Log out',
                        (nav) => onLogout(),
                    danger: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
