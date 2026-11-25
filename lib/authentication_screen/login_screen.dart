import 'package:flutter/material.dart';

import '../auth/app_router.dart';
import '../auth/session.dart';
import '../authentication_screen/create_account_screen.dart';
import '../authentication_screen/reset_password_screen.dart';
import '../authentication_screen/select_role_screen.dart';
import '../widgets/widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  String? emailError;
  String? passwordError;

  void login() {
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

    // Firebase login will go here.
    // Wrong password or unknown email will come back from Firebase and can be
    // shown with: setState(() => passwordError = 'Incorrect password');
    UserSession.signIn(email: email);

    // The saved role decides the home screen; "Choose another role" below
    // lets a user switch without signing out.
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => homeScreenForRole(UserSession.role)),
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
                  onChanged: (_) => setState(() => emailError = null),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Password',
                  hint: 'Enter your password',
                  isPassword: true,
                  controller: passwordController,
                  errorText: passwordError,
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
                PrimaryButton(text: 'Log In', onPressed: login),
                const SizedBox(height: 12),
                Center(
                  child: GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const SelectRoleScreen()),
                    ),
                    child: const Text(
                      'Choose another role',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: kGreen),
                    ),
                  ),
                ),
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