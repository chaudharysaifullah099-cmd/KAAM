import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../client_screens/client_home_screen.dart';
import '../client_screens/messages_screen.dart';
import '../database/database_service.dart';
import '../widgets/widgets.dart';
import 'browse_task_screen.dart';
import 'earning_screen.dart';
import 'my_job_screen.dart';
import 'my_offers_screen.dart';
import 'saved_jobs_screen.dart';
import 'verification_screen.dart';
import 'worker_home_screen.dart';
import 'worker_notification_screen.dart';
import 'worker_portfolio_screen.dart';
import 'worker_profile_screen.dart';
import 'worker_setting_screen.dart';

class WorkerDrawer extends StatelessWidget {
  final VoidCallback onLogout;

  const WorkerDrawer({super.key, required this.onLogout});

  String get _displayName {
    final name = UserSession.name.trim();
    return name.isEmpty ? 'Worker' : name;
  }

  String get _initials {
    final parts = UserSession.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'W';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  // Closes the drawer first, then runs onTap.
  Widget item(
    BuildContext context,
    IconData icon,
    String label,
    void Function(NavigatorState nav) onTap, {
    bool selected = false,
    bool danger = false,
  }) {
    final color = danger ? const Color(0xFFD64545) : (selected ? kGreen : kDark);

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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      onTap: () {
        final nav = Navigator.of(context);
        nav.pop();
        onTap(nav);
      },
    );
  }

  void go(NavigatorState nav, Widget screen) {
    nav.push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Drawer(
      backgroundColor: kSurface,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: kLightGreen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserAvatar(
                    imageUrl: UserSession.profileImageUrl,
                    initials: _initials,
                    radius: 28,
                    showOnlineDot: true,
                    isOnline: UserSession.isOnline,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: kDark,
                          ),
                        ),
                      ),
                      if (UserSession.isWorkerApproved && !UserSession.isAccountSuspended) ...[
                        const SizedBox(width: 6),
                        const VerifiedBadge(compact: true),
                      ],
                    ],
                  ),
                  Text(
                    UserSession.isOnline ? 'Worker · Online' : 'Worker · Offline',
                    style: TextStyle(fontSize: 12, color: kGrey),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  item(context, Icons.home_outlined, 'Home', (nav) {
                    nav.pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const WorkerHomeScreen()),
                      (route) => false,
                    );
                  }, selected: true),
                  item(context, Icons.search, 'Browse Tasks',
                      (nav) => go(nav, const BrowseTasksScreen())),
                  item(context, Icons.bookmark_border, 'Saved Jobs',
                      (nav) => go(nav, const SavedJobsScreen())),
                  item(context, Icons.work_outline, 'My Jobs',
                      (nav) => go(nav, const MyJobsScreen())),
                  item(context, Icons.local_offer_outlined, 'My Offers',
                      (nav) => go(nav, const MyOffersScreen())),
                  item(context, Icons.payments_outlined, 'Earnings & Wallet',
                      (nav) => go(nav, const EarningsScreen())),
                  item(context, Icons.collections_outlined, 'Portfolio',
                      (nav) => go(nav, const WorkerPortfolioScreen())),
                  item(context, Icons.verified_user_outlined, 'Verification',
                      (nav) => go(nav, const VerificationScreen())),
                  item(context, Icons.chat_bubble_outline, 'Messages',
                      (nav) => go(nav, const MessagesScreen(clientMode: false))),
                  item(context, Icons.notifications_none, 'Notifications',
                      (nav) => go(nav, const WorkerNotificationsScreen())),
                  item(context, Icons.person_outline, 'Profile',
                      (nav) => go(nav, const WorkerMyProfileScreen())),
                  item(context, Icons.settings_outlined, 'Settings',
                      (nav) => go(nav, const WorkerSettingsScreen())),
                  item(
                    context,
                    Icons.swap_horiz,
                    'Switch to Client',
                    (nav) {
                      UserSession.saveProfile(role: 'client');
                      DatabaseService.instance.saveProfile();
                      nav.pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const ClientHomeScreen(),
                        ),
                        (route) => false,
                      );
                    },
                  ),
                  const Divider(height: 24),
                  item(context, Icons.logout, 'Log out', (nav) => onLogout(),
                      danger: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
