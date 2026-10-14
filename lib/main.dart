import 'package:flutter/material.dart';

import 'Welcome Screens/splashscreen.dart';

void main() {
  runApp(const KaamApp());
}

class KaamApp extends StatelessWidget {
  const KaamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kaam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Poppins'),
      home: const SplashScreen(
        next: Scaffold(body: Center(child: Text('Next screen'))),
      ),
    );
  }
}