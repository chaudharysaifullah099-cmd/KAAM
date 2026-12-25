import 'package:flutter/material.dart';

import '../authentication_screen/create_account_screen.dart';
import '../authentication_screen/login_screen.dart';
import '../widgets/widgets.dart';

class GetStartedScreen extends StatelessWidget {
  const GetStartedScreen({super.key});

  void _openCreateAccount(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateAccountScreen()),
    );
  }

  void _openLogin(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: ResponsiveWrapper(
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        const KaamLogo(size: 88),
                        const SizedBox(height: 24),
                        Text(
                          'KAAM',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: kDark,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Small tasks. Real opportunities.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: kGreen,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Connect with trusted workers for everyday tasks, or find work that fits your skills.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: kGrey,
                            height: 1.6,
                          ),
                        ),
                        const Spacer(flex: 3),
                        PrimaryButton(
                          text: 'Create Account',
                          onPressed: () => _openCreateAccount(context),
                        ),
                        const SizedBox(height: 12),
                        OutlineGreenButton(
                          text: 'Login',
                          onPressed: () => _openLogin(context),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'For clients and workers',
                          style: TextStyle(
                            fontSize: 12,
                            color: kGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
