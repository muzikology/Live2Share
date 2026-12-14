// Flutter integration test: sign up -> navigate to accommodations -> open property details -> open apply form
// Run with: flutter test integration_test/flutter_app_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:live2share/main.dart' as app;
import 'package:flutter/material.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Sign up and open application form', (WidgetTester tester) async {
    app.main();
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // From LoginPage, tap Sign Up
    final signUpLink = find.text('Sign Up');
    expect(signUpLink, findsWidgets);
    await tester.tap(signUpLink.first);
    await tester.pumpAndSettle();

    // Fill sign up form
    await tester.enterText(find.widgetWithText(TextFormField, 'First Name'), 'CI');
    await tester.enterText(find.widgetWithText(TextFormField, 'Last Name'), 'Tester');
    final unique = DateTime.now().millisecondsSinceEpoch;
    final username = 'e2e_user_$unique';
    final email = 'e2e_$unique@example.com';
    await tester.enterText(find.widgetWithText(TextFormField, 'Username'), username);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'Password123!');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm Password'), 'Password123!');

    // Submit sign up
    final signUpButton = find.text('Sign Up').last;
    await tester.tap(signUpButton);
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // Now on HomePage, tap Find Accommodation
    final findAccommodation = find.text('Find Accommodation');
    expect(findAccommodation, findsOneWidget);
    await tester.tap(findAccommodation);
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // Wait for accommodations list and tap the first 'View Details' button
    final viewDetails = find.text('View Details');
    expect(viewDetails, findsWidgets);
    await tester.tap(viewDetails.first);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // On Property Details, tap 'Apply' to open the application bottom sheet
    final applyButton = find.widgetWithText(ElevatedButton, 'Apply');
    expect(applyButton, findsOneWidget);
    await tester.tap(applyButton);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Verify application form opened by finding the submit button
    final submitButton = find.text('Submit Application');
    expect(submitButton, findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
