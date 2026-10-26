import 'package:flutter/material.dart';
import '../auth/session.dart';
import '../authentication_screen/login_screen.dart';
import '../widgets/widgets.dart';
import '../profile_screens/setup_profile_screen.dart';

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();

  String role = 'client';
  bool agreed = true;

  String? nameError;
  String? emailError;
  String? passwordError;
  String? confirmError;
  bool termsError = false;

  void createAccount() {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirm = confirmController.text;
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

    setState(() {
      nameError = name.isEmpty ? 'Full name is required' : null;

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
      } else {
        passwordError = null;
      }

      if (confirm.isEmpty) {
        confirmError = 'Please repeat your password';
      } else if (confirm != password) {
        confirmError = 'Passwords do not match';
      } else {
        confirmError = null;
      }

      termsError = !agreed;
    });

    if (nameError != null ||
        emailError != null ||
        passwordError != null ||
        confirmError != null ||
        termsError) {
      return;
    }

    // Firebase sign up will go here
    UserSession.signUp(name: name, email: email, role: role);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => SetupProfileScreen(role: role)),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmController.dispose();
    super.dispose();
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
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Create Your Account',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Full Name',
                  hint: 'Ayesha Khan',
                  controller: nameController,
                  errorText: nameError,
                  onlyAlphabets: true,
                  onChanged: (_) => setState(() => nameError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Email Address',
                  hint: 'you@example.com',
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  errorText: emailError,
                  onChanged: (_) => setState(() => emailError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Password',
                  hint: 'Create a password',
                  isPassword: true,
                  controller: passwordController,
                  errorText: passwordError,
                  alphanumeric: true,
                  // Also re-checks the match, so the "do not match" message
                  // goes away when this field is the one that was fixed.
                  onChanged: (_) => setState(() {
                    passwordError = null;
                    if (confirmController.text.isNotEmpty) {
                      confirmError =
                      confirmController.text == passwordController.text
                          ? null
                          : 'Passwords do not match';
                    }
                  }),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Confirm Password',
                  hint: 'Repeat password',
                  isPassword: true,
                  controller: confirmController,
                  errorText: confirmError,
                  alphanumeric: true,
                  // Shows the mismatch while typing and clears it as soon as
                  // both passwords are the same.
                  onChanged: (value) => setState(() {
                    confirmError =
                    value.isEmpty || value == passwordController.text
                        ? null
                        : 'Passwords do not match';
                  }),
                ),
                const SizedBox(height: 16),
                const Text(
                  'I want to join as',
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: agreed,
                        activeColor: kGreen,
                        onChanged: (v) => setState(() {
                          agreed = v ?? false;
                          termsError = false;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'I agree to the Terms and Conditions',
                      style: TextStyle(fontSize: 12, color: kDark),
                    ),
                  ],
                ),
                if (termsError)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Please agree to the Terms and Conditions',
                      style: TextStyle(fontSize: 11, color: Color(0xFFD64545)),
                    ),
                  ),
                const SizedBox(height: 20),
                PrimaryButton(text: 'Create Account', onPressed: createAccount),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomLink(
        text: 'Already have an account?',
        link: 'Log in',
        onTap: () => Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        ),
      ),
    );
  }
}