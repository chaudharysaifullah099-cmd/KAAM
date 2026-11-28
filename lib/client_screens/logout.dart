import 'package:flutter/material.dart';

// Change this path if your login screen file is somewhere else.
import '../auth/auth_service.dart';
import '../auth/session.dart';
import '../authentication_screen/login_screen.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';

Future<void> confirmLogout(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Log out?'),
      content: const Text('You will need to log in again.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text(
            'Log out',
            style: TextStyle(color: Color(0xFFD64545)),
          ),
        ),
      ],
    ),
  );

  if (ok != true || !context.mounted) return;

  String? signOutError;
  try {
    await AuthService.instance.signOut();
  } catch (e) {
    signOutError = friendlyAuthMessage(e);
  }

  if (!context.mounted) return;

  UserSession.clear();
  appState.reset();
  showAppToast(context, signOutError ?? 'Logged out successfully');
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (route) => false,
  );
}