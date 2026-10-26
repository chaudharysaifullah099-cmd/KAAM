import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaam/authentication_screen/create_account_screen.dart';

void main() {
  testWidgets('password fields stay editable after validation errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: CreateAccountScreen()));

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
}
