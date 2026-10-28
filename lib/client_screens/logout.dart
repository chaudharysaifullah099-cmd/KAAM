import 'package:flutter/material.dart';

// Change this path if your login screen file is somewhere else.
import '../authentication_screen/login_screen.dart';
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

  // Firebase sign out will go here
  showAppToast(context, 'Logged out successfully');
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (route) => false,
  );
}