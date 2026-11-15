import 'package:flutter/material.dart';
import '../authentication_screen/create_account_screen.dart';
import '../authentication_screen/login_screen.dart';
import '../widgets/widgets.dart';
class GetStartedScreen extends StatelessWidget {
  const GetStartedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: kLightGreen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircleAvatar(
                              radius: 16, backgroundColor: kNavy),
                          Container(width: 80, height: 2, color: kGreen),
                          const CircleAvatar(
                              radius: 16, backgroundColor: kGreen),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: 120,
                        height: 72,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(width: 50, height: 6, color: kGreen),
                            const SizedBox(height: 8),
                            Container(width: 80, height: 4, color: kBorder),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Find Work. Get Things Done.',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w700, color: kDark),
              ),
              const SizedBox(height: 10),
              Text(
                'Post small tasks or find nearby and remote work. Connect with people who have the right skills.',
                style: TextStyle(fontSize: 13, color: kGrey, height: 1.5),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                text: 'Get Started',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const CreateAccountScreen()),
                ),
              ),
              const SizedBox(height: 12),
              OutlineGreenButton(
                text: 'I Already Have an Account',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}