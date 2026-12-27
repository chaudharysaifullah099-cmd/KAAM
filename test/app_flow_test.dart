import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaam/auth/auth_service.dart';
import 'package:kaam/auth/session.dart';
import 'package:kaam/authentication_screen/create_account_screen.dart';
import 'package:kaam/authentication_screen/login_screen.dart';
import 'package:kaam/client_screens/client_home_screen.dart';
import 'package:kaam/client_screens/post_task_screen.dart';
import 'package:kaam/client_screens/sample_data.dart';
import 'package:kaam/main.dart';
import 'package:kaam/authentication_screen/select_role_screen.dart';
import 'package:kaam/profile_screens/setup_profile_screen.dart';
import 'package:kaam/worker_screens/worker_home_screen.dart';
import 'package:kaam/widgets/widgets.dart';

import 'fake_auth_service.dart';

// The default test font makes every glyph a square, which hides real layout
// problems. Loading Poppins makes the overflow checks meaningful.
Future<void> loadRealFonts() async {
  final loader = FontLoader('Poppins')
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-Bold.ttf'));
  await loader.load();
}

void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(loadRealFonts);
  setUp(() {
    AuthService.instance = FakeAuthService();
    UserSession.clear();
    // The client tasks are shared, so reset them for every test.
    myTasks
      ..clear()
      ..addAll(sampleTasks);
  });

  tearDown(() => AuthService.instance = FirebaseAuthService());

  testWidgets('app starts on the splash and lands on the welcome screen', (
      tester,
      ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const KaamApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('KAAM'), findsWidgets);
    expect(find.text('Small tasks. Real opportunities.'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('a worker who signs up lands on the worker home (gated until admin verification)', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const KaamApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Ali Ahmed');
    await tester.enterText(find.byType(TextField).at(1), 'ali@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.enterText(find.byType(TextField).at(3), 'secret123');
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    // Navigation change: after creating an account, return to Login and sign
    // in manually.
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'ali@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectRoleScreen), findsOneWidget);
    await tester.tap(find.text('Worker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(SetupProfileScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Ali Ahmed');
    await tester.enterText(find.byType(TextField).at(1), 'Sahiwal');
    await tester.tap(find.text('Design'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(WorkerHomeScreen), findsOneWidget);
    expect(find.textContaining('Hi, Ali'), findsOneWidget);
    // Unverified worker must not access protected worker portal features.
    expect(find.text('Admin verification required'), findsOneWidget);
    expect(find.text('Go to Verification'), findsOneWidget);
    expect(find.text('Browse All Tasks'), findsNothing);
    expect(find.text('Your KAAM Score'), findsNothing);
    expect(UserSession.skills, contains('Design'));
    expect(UserSession.isWorkerProfileComplete, isTrue);
    expect(UserSession.isWorkerApproved, isFalse);
  });

  testWidgets('a client who signs up lands on the client home', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const KaamApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Ayesha Khan');
    await tester.enterText(find.byType(TextField).at(1), 'ayesha@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.enterText(find.byType(TextField).at(3), 'secret123');
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    // Navigation change: after creating an account, return to Login and sign
    // in manually.
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'ayesha@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectRoleScreen), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Ayesha Khan');
    await tester.enterText(find.byType(TextField).at(1), 'Sahiwal');
    await tester.tap(find.text('Save Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(ClientHomeScreen), findsOneWidget);
    expect(find.textContaining('Hello, Ayesha'), findsOneWidget);
  });

  testWidgets('a client can post a task from the client home', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const KaamApp());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectRoleScreen), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(ClientHomeScreen), findsOneWidget);

    // Post a Task is its own screen now (it used to be a bottom sheet).
    await tester.tap(find.text('+ Post a Task'));
    await tester.pumpAndSettle();
    expect(find.byType(PostTaskScreen), findsOneWidget);

    final fields = find.descendant(
      of: find.byType(PostTaskScreen),
      matching: find.byType(TextField),
    );
    // Fields in order: title, description, budget.
    await tester.enterText(fields.at(0), 'Paint my fence');
    await tester.tap(find.descendant(
      of: find.byType(PostTaskScreen),
      matching: find.widgetWithText(SelectChip, 'Design'),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), 'Paint the front fence white');
    await tester.enterText(fields.at(2), '2500');

    // Pick a deadline with the date picker.
    await tester.ensureVisible(find.text('Select a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Post Task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Post Task'));
    await tester.pumpAndSettle();

    expect(find.byType(PostTaskScreen), findsNothing);
    expect(find.text('Paint my fence'), findsOneWidget);
  });

  testWidgets('the post task screen blocks a task with no title or category', (
      tester,
      ) async {
    usePhoneSize(tester);
    await tester.pumpWidget(const MaterialApp(home: PostTaskScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Post Task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Post Task'));
    await tester.pumpAndSettle();

    expect(find.text('Task title is required'), findsOneWidget);
    expect(find.text('Select a category'), findsOneWidget);
  });
}