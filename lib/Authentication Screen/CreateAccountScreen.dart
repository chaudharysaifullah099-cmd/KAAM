import 'package:flutter/material.dart';
import '../Authentication Screen/loginScreen.dart';
import '../Widgets/Widget.dart';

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
          padding: const EdgeInsets.all(24),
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
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Email Address',
                hint: 'you@example.com',
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Password',
                hint: 'Create a password',
                isPassword: true,
                controller: passwordController,
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Confirm Password',
                hint: 'Repeat password',
                isPassword: true,
                controller: confirmController,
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
                      onChanged: (v) => setState(() => agreed = v ?? false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'I agree to the Terms and Conditions',
                    style: TextStyle(fontSize: 12, color: kDark),
                  ),
                ],
              ),
              // const SizedBox(height: 20),
              // PrimaryButton(
              //   text: 'Create Account',
              //   onPressed: agreed
              //       ? () => Navigator.push(
              //     context,
              //     MaterialPageRoute(
              //         // builder: (_) => const SetupProfileScreen()),
              //   )
              //       : null,
              // ),
            ],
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