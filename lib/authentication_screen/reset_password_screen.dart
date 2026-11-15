import 'package:flutter/material.dart';
import '../widgets/widgets.dart';
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});
  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}
class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final emailController = TextEditingController();
  // '' = nothing, 'success' = link sent, 'error' = no account
  String status = '';
  @override
  void dispose() {
    emailController.dispose();
    super.dispose();
  }
  void sendResetLink() {
    final email = emailController.text.trim();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    final ok = emailRegex.hasMatch(email);
    setState(() => status = ok ? 'success' : 'error');
  }
  Widget banner(bool success) {
    final color = success ? kGreen : const Color(0xFFD64545);
    final bg = success ? kLightGreen : const Color(0xFFFDECEC);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(success ? Icons.check : Icons.error_outline,
              size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              success
                  ? 'Reset link sent. Check your inbox.'
                  : 'No account found with this email.',
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kBorder),
                  ),
                  child: Icon(Icons.chevron_left, size: 20, color: kDark),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Reset Your Password',
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: kDark),
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the email linked to your account and we will send you a link to reset your password.',
                style: TextStyle(fontSize: 13, color: kGrey, height: 1.5),
              ),
              const SizedBox(height: 20),
              AppTextField(
                label: 'Email Address',
                hint: 'you@example.com',
                icon: Icons.mail_outline,
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),
              PrimaryButton(text: 'Send Reset Link', onPressed: sendResetLink),
              if (status == 'success') banner(true),
              if (status == 'error') banner(false),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 20),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Text(
              'Back to Login',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: kGreen),
            ),
          ),
        ),
      ),
    );
  }
}