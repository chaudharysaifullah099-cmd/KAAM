import 'package:flutter/material.dart';

import '../auth/app_router.dart';
import '../auth/auth_service.dart';
import '../auth/session.dart';
import '../database/database_service.dart';
import '../authentication_screen/create_account_screen.dart';
import '../authentication_screen/reset_password_screen.dart';
import '../authentication_screen/select_role_screen.dart';
import '../widgets/widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.newUserAfterLogin = false});

  /// When true (e.g. user just came back from Create Account), role selection
  /// uses `newUser: true` so the "Set Up Profile" step is shown for new users.
  final bool newUserAfterLogin;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  String? emailError;
  String? passwordError;
  bool emailLoading = false;
  bool googleLoading = false;

  Future<void> login() async {
    final email = emailController.text.trim();
    // The password is not trimmed: spaces can be part of a password, and
    // Create Account does not trim it either.
    final password = passwordController.text;
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    final alphanumericRegex = RegExp(r'^(?=.*[A-Za-z])(?=.*[0-9])[A-Za-z0-9]+$');

    setState(() {
      if (email.isEmpty) {
        emailError = 'Email is required';
      } else if (!emailRegex.hasMatch(email)) {
        emailError = 'Enter a valid email';
      } else {
        emailError = null;
      }

      if (password.isEmpty) {
        passwordError = 'Password is required';
      } else if (password.length < 6) {
        passwordError = 'Password must be at least 6 characters';
      } else if (!alphanumericRegex.hasMatch(password)) {
        passwordError = 'Password must be alphanumeric';
      } else {
        passwordError = null;
      }
    });

    if (emailError != null || passwordError != null) return;

    setState(() => emailLoading = true);
    try {
      final user = await AuthService.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      if (!mounted) return;
      setState(() => emailLoading = false);
      UserSession.signIn(
        email: user.email.isEmpty ? email : user.email,
        name: user.displayName,
        role: UserSession.role,
      );
      await DatabaseService.instance.syncCurrentUser();
      final isAdmin = await AuthService.instance.isCurrentUserAdmin();
      UserSession.setAdminClaim(isAdmin);
      if (!isAdmin && UserSession.accountStatus == 'suspended') {
        await AuthService.instance.signOut();
        UserSession.clear();
        if (!mounted) return;
        setState(() {
          emailLoading = false;
          googleLoading = false;
        });
        showAppToast(context, 'Your account has been suspended. Contact support.');
        return;
      }
      _goAfterLogin(isAdmin: isAdmin);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        emailLoading = false;
        if (e.code == 'wrong-password' ||
            e.code == 'invalid-credential' ||
            e.code == 'user-not-found') {
          passwordError = e.message;
        }
      });
      if (e.code != 'wrong-password' &&
          e.code != 'invalid-credential' &&
          e.code != 'user-not-found') {
        showAppToast(context, e.message);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => emailLoading = false);
      showAppToast(context, friendlyAuthMessage(e));
    }
  }

  Future<void> googleLogin() async {
    setState(() => googleLoading = true);
    try {
      final user = await AuthService.instance.signInWithGoogle();
      if (!mounted) return;
      setState(() => googleLoading = false);
      UserSession.signIn(
        email: user.email,
        name: user.displayName,
        role: UserSession.role,
      );
      await DatabaseService.instance.syncCurrentUser();
      final isAdmin = await AuthService.instance.isCurrentUserAdmin();
      UserSession.setAdminClaim(isAdmin);
      if (!isAdmin && UserSession.accountStatus == 'suspended') {
        await AuthService.instance.signOut();
        UserSession.clear();
        if (!mounted) return;
        setState(() {
          emailLoading = false;
          googleLoading = false;
        });
        showAppToast(context, 'Your account has been suspended. Contact support.');
        return;
      }
      _goAfterLogin(isAdmin: isAdmin);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => googleLoading = false);
      showAppToast(context, e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => googleLoading = false);
      showAppToast(context, friendlyAuthMessage(e));
    }
  }

  void _goAfterLogin({required bool isAdmin}) {
    if (isAdmin) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => homeScreenForRole('admin')),
        (route) => false,
      );
      return;
    }
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => SelectRoleScreen(newUser: widget.newUserAfterLogin),
      ),
      (route) => false,
    );
  }


  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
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
                  'Welcome Back',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 4),
                Text(
                  'Log in to continue to KAAM.',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 24),
                AppTextField(
                  label: 'Email',
                  hint: 'you@example.com',
                  icon: Icons.mail_outline,
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  errorText: emailError,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const <String>[],
                  onChanged: (_) => setState(() => emailError = null),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Password',
                  hint: 'Enter your password',
                  isPassword: true,
                  controller: passwordController,
                  errorText: passwordError,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const <String>[],
                  onChanged: (_) => setState(() => passwordError = null),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const ResetPasswordScreen()),
                    ),
                    child: const Text(
                      'Forgot Password?',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kGreen),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  text: 'Log In',
                  onPressed: emailLoading || googleLoading ? null : login,
                ),
                const SizedBox(height: 12),
                OutlineGreenButton(
                  text: 'Continue with Google',
                  onPressed: emailLoading || googleLoading ? null : googleLogin,
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomLink(
        text: 'New to KAAM?',
        link: 'Create Account',
        onTap: () => Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
        ),
      ),
    );
  }
}