import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../authentication_screen/create_account_screen.dart';
import '../authentication_screen/reset_password_screen.dart';
import '../widgets/widgets.dart';
import '../profile_screens/setup_profile_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  String role = 'client';
  String? emailError;
  String? passwordError;

  void login() {
    final email = emailController.text.trim();
    final password = passwordController.text.trim();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

    setState(() {
      if (email.isEmpty) {
        emailError = 'Email is required';
      } else if (!emailRegex.hasMatch(email)) {
        emailError = 'Enter a valid email';
      } else {
        emailError = null;
      }
      passwordError = password.isEmpty ? 'Password is required' : null;
    });

    if (emailError != null || passwordError != null) return;

    // Firebase login will go here
    UserSession.signIn(email: email, role: role);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
          builder: (_) => SetupProfileScreen(role: UserSession.role)),
    );
  }

  Widget roleCard(String value, String title, String subtitle) {
    final selected = role == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => role = value),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? kLightGreen : Colors.white,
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
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: kDark),
              ),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: const TextStyle(fontSize: 11, color: kGrey)),
            ],
          ),
        ),
      ),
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
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const KaamLogo(size: 40),
              const SizedBox(height: 24),
              const Text(
                'Welcome Back',
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: kDark),
              ),
              const SizedBox(height: 4),
              const Text(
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
              const SizedBox(height: 16),
              const Text(
                'I want to log in as',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  roleCard('client', 'Client', 'Post tasks'),
                  const SizedBox(width: 12),
                  roleCard('worker', 'Worker', 'Find work'),
                ],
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
            ],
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