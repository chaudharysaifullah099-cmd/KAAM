import 'package:flutter/material.dart';

import '../client_screens/client_home_screen.dart';
import '../worker_screens/worker_home_screen.dart';

/// Single place that decides where a user lands based on the signed in role.
Widget homeScreenForRole(String role) {
  return role == 'worker' ? const WorkerHomeScreen() : const ClientHomeScreen();
}
