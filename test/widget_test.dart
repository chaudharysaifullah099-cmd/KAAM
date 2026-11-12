
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaam/authentication_screen/login_screen.dart';
import 'package:kaam/client_screens/client_home_screen.dart';
import 'package:kaam/welcome_screens/get_started_screen.dart';
import 'package:kaam/widgets/widgets.dart';

void main() {
  testWidgets('LoginScreen shows errors for empty fields', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.tap(find.text('Log In'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  testWidgets('LoginScreen rejects an invalid email', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.enterText(find.byType(TextField).first, 'not-an-email');
    await tester.enterText(find.byType(TextField).last, 'secret123');
    await tester.tap(find.text('Log In'));
    await tester.pump();

    expect(find.text('Enter a valid email'), findsOneWidget);
  });

  testWidgets(
    'LoginScreen navigates to the client home on valid input',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(
        find.byType(TextField).first,
        'user@example.com',
      );
      await tester.enterText(
        find.byType(TextField).last,
        'secret123',
      );

      await tester.tap(find.text('Log In'));
      await tester.pumpAndSettle();

      expect(find.byType(ClientHomeScreen), findsOneWidget);
    },
  );

  testWidgets('GetStartedScreen opens the login screen', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GetStartedScreen()));

    await tester.tap(find.text('I Already Have an Account'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('ClientHomeScreen renders the key sections', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ClientHomeScreen()));

    expect(find.textContaining('Hello,'), findsOneWidget);
    expect(find.text('Recent Tasks'), findsOneWidget);
    expect(find.text('Recommended Workers'), findsOneWidget);
    expect(find.text('Restaurant Menu Design'), findsOneWidget);
    expect(find.text('Ali Ahmed'), findsOneWidget);
  });

  testWidgets('SectionHeader hides See all when there is no handler',
          (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SectionHeader(title: 'Recent Tasks'),
            ),
          ),
        );

        expect(find.text('See all'), findsNothing);
      });

  testWidgets(
    'ClientHomeScreen shows See all for sections that have a handler',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ClientHomeScreen()));

      expect(find.text('See all'), findsNWidgets(2));
    },
  );
}
