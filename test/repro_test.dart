import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaam/auth/auth_service.dart';
import 'package:kaam/authentication_screen/create_account_screen.dart';
import 'package:kaam/authentication_screen/login_screen.dart';
import 'package:kaam/authentication_screen/reset_password_screen.dart';
import 'package:kaam/authentication_screen/select_role_screen.dart';
import 'package:kaam/worker_screens/worker_home_screen.dart';

import 'fake_auth_service.dart';

void main() {
  late FakeAuthService auth;

  setUp(() {
    auth = FakeAuthService();
    AuthService.instance = auth;
  });

  tearDown(() => AuthService.instance = FirebaseAuthService());

  testWidgets('password fields stay editable after validation errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: CreateAccountScreen()));
    expect(find.text('I want to'), findsNothing);

    await tester.enterText(find.byType(TextField).at(0), 'Ali Ahmed');
    await tester.enterText(find.byType(TextField).at(1), 'ali@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'abc');
    await tester.enterText(find.byType(TextField).at(3), 'xyz');

    await tester.ensureVisible(find.text('Create Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    expect(find.text('Password must be at least 6 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsNothing);

    await tester.enterText(find.byType(TextField).at(3), 'secret123');
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsNothing);

    expect(
      tester.widget<TextField>(find.byType(TextField).at(2)).controller!.text,
      'secret123',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(3)).controller!.text,
      'secret123',
    );
  });

  testWidgets('login shows the Firebase error under the password field', (
    tester,
  ) async {
    auth.failure = const AuthFailure('Incorrect password.', code: 'wrong-password');
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    expect(find.text('Incorrect password.'), findsOneWidget);
  });

  testWidgets('reset password screen shows the Firebase error', (tester) async {
    auth.failure = const AuthFailure(
      'No account found for this email.',
      code: 'user-not-found',
    );
    await tester.pumpWidget(const MaterialApp(home: ResetPasswordScreen()));

    await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
    await tester.tap(find.text('Send Reset Link'));
    await tester.pumpAndSettle();

    expect(find.text('No account found for this email.'), findsOneWidget);
  });

  testWidgets('login opens role selection before the worker home', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.enterText(find.byType(TextField).at(0), 'ali@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();

    expect(find.byType(SelectRoleScreen), findsOneWidget);
    await tester.tap(find.text('Worker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.byType(WorkerHomeScreen), findsOneWidget);
  });
}
