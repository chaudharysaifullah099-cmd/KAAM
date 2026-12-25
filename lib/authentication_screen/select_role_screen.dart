import 'package:flutter/material.dart';

import '../auth/app_router.dart';
import '../auth/session.dart';
import '../database/database_service.dart';
import '../profile_screens/setup_profile_screen.dart';
import '../widgets/widgets.dart';
import 'create_account_screen.dart';
import 'login_screen.dart';

class SelectRoleScreen extends StatefulWidget {
  final bool newUser;
  /// When true, this screen is used before authentication (from Get Started).
  /// Continue will store the chosen role locally and route to Login/Register.
  final bool preAuth;

  const SelectRoleScreen({super.key, this.newUser = false, this.preAuth = false});

  @override
  State<SelectRoleScreen> createState() => _SelectRoleScreenState();
}

class _SelectRoleScreenState extends State<SelectRoleScreen> {
  String role = UserSession.role;

  Widget roleCard(String value, String title, String subtitle) {
    final selected = role == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => role = value),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? kLightGreen : kCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? kGreen : kBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: kDark),
              ),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: TextStyle(fontSize: 11, color: kGrey)),
            ],
          ),
        ),
      ),
    );
  }

  void continueToHome() {
    UserSession.saveProfile(role: role);
    DatabaseService.instance.saveProfile();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => widget.newUser
            ? SetupProfileScreen(role: role)
            : homeScreenForRole(UserSession.role),
      ),
      (route) => false,
    );
  }

  void _continuePreAuthToLogin() {
    UserSession.role = role;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  void _continuePreAuthToCreateAccount() {
    UserSession.role = role;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const KaamLogo(size: 40),
                const SizedBox(height: 24),
                Text(
                  'Continue as',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose how you want to use KAAM',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    roleCard('client', 'Client', 'Post tasks'),
                    const SizedBox(width: 12),
                    roleCard('worker', 'Worker', 'Find work'),
                  ],
                ),
                const SizedBox(height: 24),
                if (widget.preAuth) ...[
                  PrimaryButton(text: 'Create Account', onPressed: _continuePreAuthToCreateAccount),
                  const SizedBox(height: 10),
                  OutlineGreenButton(text: 'Log In', onPressed: _continuePreAuthToLogin),
                ] else
                  PrimaryButton(text: 'Continue', onPressed: continueToHome),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
