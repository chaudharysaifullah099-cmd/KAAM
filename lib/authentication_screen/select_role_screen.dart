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

  Widget _roleCard({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required Color accentSoft,
  }) {
    final selected = role == value;
    final Color iconBackground = selected
        ? accent.withValues(alpha: 0.16)
        : accentSoft;
    final Color badgeColor = selected ? accent : Colors.transparent;

    return Semantics(
      button: true,
      selected: selected,
      label: '$title role. $subtitle',
      child: GestureDetector(
        onTap: () => setState(() => role = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? accentSoft : kCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? accent : kBorder,
              width: selected ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: selected ? 0.06 : 0.03),
                blurRadius: selected ? 16 : 10,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: iconBackground,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, color: accent, size: 30),
                  ),
                  const Spacer(),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? accent : kBorder,
                        width: 1.4,
                      ),
                    ),
                    child: selected
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: kDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: kGrey,
                ),
              ),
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
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color workerAccent =
        isDark ? const Color(0xFFF2B45C) : const Color(0xFFD9831F);
    final Color workerSoft =
        isDark ? const Color(0xFF3A2E1A) : const Color(0xFFFFF6E8);

    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const KaamLogo(size: 42),
                const SizedBox(height: 28),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: kLightGreen,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: kGreen.withValues(alpha: 0.18)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people_alt_rounded, size: 15, color: kGreen),
                      const SizedBox(width: 8),
                      Text(
                        'Choose your role',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: kGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Continue as',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: kDark,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose how you want to use KAAM. Select the option that fits you best.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: kGrey,
                  ),
                ),
                const SizedBox(height: 28),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 360;
                    Widget client = _roleCard(
                      value: 'client',
                      title: 'Client',
                      subtitle: 'Find and hire skilled workers.',
                      icon: Icons.person_search_rounded,
                      accent: kGreen,
                      accentSoft: kLightGreen,
                    );
                    Widget worker = _roleCard(
                      value: 'worker',
                      title: 'Worker',
                      subtitle: 'Find jobs and offer your services.',
                      icon: Icons.handyman_rounded,
                      accent: workerAccent,
                      accentSoft: workerSoft,
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          client,
                          const SizedBox(height: 14),
                          worker,
                        ],
                      );
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: client),
                          const SizedBox(width: 14),
                          Expanded(child: worker),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 28),
                if (widget.preAuth) ...[
                  PrimaryButton(
                    text: 'Create Account',
                    onPressed: _continuePreAuthToCreateAccount,
                  ),
                  const SizedBox(height: 12),
                  OutlineGreenButton(
                    text: 'Log In',
                    onPressed: _continuePreAuthToLogin,
                  ),
                ] else
                  PrimaryButton(text: 'Continue', onPressed: continueToHome),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
