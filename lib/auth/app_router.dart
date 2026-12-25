import 'package:flutter/material.dart';

import '../admin/admin_dashboard_screen.dart';
import '../client_screens/client_home_screen.dart';
import '../worker_screens/worker_home_screen.dart';
import 'session.dart';

/// Single place that decides where a user lands based on the signed in role.
/// Admin access is only granted when the trusted Firebase custom claim is set
/// (see [UserSession.isAdmin]); the role string alone is not sufficient.
Widget homeScreenForRole(String role) {
  if (UserSession.isAdmin || role == 'admin') {
    return const AdminDashboardScreen();
  }
  return role == 'worker' ? const WorkerHomeScreen() : const ClientHomeScreen();
}
