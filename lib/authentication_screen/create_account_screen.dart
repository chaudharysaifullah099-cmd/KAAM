import 'package:flutter/material.dart';
import '../auth/app_router.dart';
import '../auth/auth_service.dart';
import '../auth/session.dart';
import '../database/database_service.dart';
import '../authentication_screen/login_screen.dart';
import '../authentication_screen/select_role_screen.dart';
import '../widgets/widgets.dart';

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

  bool agreed = true;

  String? nameError;
  String? emailError;
  String? passwordError;
  String? confirmError;
  bool termsError = false;
  bool emailLoading = false;
  bool googleLoading = false;

  Future<void> createAccount() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirm = confirmController.text;
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    final alphanumericRegex = RegExp(r'^(?=.*[A-Za-z])(?=.*[0-9])[A-Za-z0-9]+$');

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
      } else if (!alphanumericRegex.hasMatch(password)) {
        passwordError = 'Password must be alphanumeric';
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

    setState(() => emailLoading = true);
    try {
      final user = await AuthService.instance.registerWithEmailAndPassword(
        email: email,
        password: password,
        displayName: name,
      );
      if (!mounted) return;
      setState(() => emailLoading = false);
      UserSession.signUp(
        name: user.displayName ?? name,
        email: user.email.isEmpty ? email : user.email,
      );
      // Do not persist the default role before explicit role selection.
      // Firestore rules allow one-time role selection only when no valid role is set.
      final prevRole = UserSession.role;
      UserSession.role = '';
      DatabaseService.instance.saveProfile();
      UserSession.role = prevRole.isEmpty ? 'client' : prevRole;
      // Navigation change: after successfully creating an account, return to
      // Login so the user signs in manually.
      _goToLogin();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        emailLoading = false;
        if (e.code == 'weak-password') {
          passwordError = e.message;
        } else if (e.code == 'email-already-in-use' ||
            e.code == 'invalid-email') {
          emailError = e.message;
        }
      });
      if (e.code != 'weak-password' &&
          e.code != 'email-already-in-use' &&
          e.code != 'invalid-email') {
        showAppToast(context, e.message);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => emailLoading = false);
      showAppToast(context, friendlyAuthMessage(e));
    }
  }

  Future<void> googleSignUp() async {
    setState(() => googleLoading = true);
    try {
      final user = await AuthService.instance.signInWithGoogle();
      if (!mounted) return;
      setState(() => googleLoading = false);
      UserSession.signUp(
        name: user.displayName ?? UserSession.nameFromEmail(user.email),
        email: user.email,
      );
      // Do not persist the default role before explicit role selection.
      final prevRole = UserSession.role;
      UserSession.role = '';
      DatabaseService.instance.saveProfile();
      UserSession.role = prevRole.isEmpty ? 'client' : prevRole;
      final isAdmin = await AuthService.instance.isCurrentUserAdmin();
      UserSession.setAdminClaim(isAdmin);
      if (isAdmin) {
        if (!mounted) return;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => homeScreenForRole('admin')),
          (route) => false,
        );
        return;
      }
      _goToRoleSelection();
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

  /// Used by Continue with Google on this screen: role selection for new users.
  void _goToRoleSelection() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const SelectRoleScreen(newUser: true)),
    );
  }

  /// After creating an account with email, return to Login (user signs in
  /// manually); once signed in, new-user role + profile setup still happens.
  void _goToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen(newUserAfterLogin: true)),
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
                Text(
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
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) => setState(() => nameError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Email Address',
                  hint: 'you@example.com',
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  errorText: emailError,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const <String>[],
                  onChanged: (_) => setState(() => emailError = null),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Password',
                  hint: 'Create a password',
                  isPassword: true,
                  controller: passwordController,
                  errorText: passwordError,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const <String>[],
                  // Clear the previous validation so the fields stay editable.
                  onChanged: (_) => setState(() {
                    passwordError = null;
                    confirmError = null;
                  }),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Confirm Password',
                  hint: 'Repeat password',
                  isPassword: true,
                  controller: confirmController,
                  errorText: confirmError,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const <String>[],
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
                    Expanded(
                      child: Text(
                        'I agree to the Terms and Conditions',
                        style: TextStyle(fontSize: 12, color: kDark),
                      ),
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
                PrimaryButton(
                  text: 'Create Account',
                  onPressed: emailLoading || googleLoading ? null : createAccount,
                ),
                const SizedBox(height: 12),
                OutlineGreenButton(
                  text: 'Continue with Google',
                  onPressed: emailLoading || googleLoading ? null : googleSignUp,
                ),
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