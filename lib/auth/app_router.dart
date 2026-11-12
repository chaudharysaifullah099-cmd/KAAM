
import 'package:flutter/material.dart';

import '../client_screens/client_home_screen.dart';
import '../worker_screens/worker_home_screen.dart';

Widget homeScreenForRole(String role) {
  if (role.toLowerCase() == 'worker') {
    return const WorkerHomeScreen();
  }

  return const ClientHomeScreen();
}
