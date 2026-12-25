import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:classroom_observation_app/screens/login_screen.dart';
import 'package:classroom_observation_app/screens/splash_screen.dart';
import 'package:classroom_observation_app/theme.dart';

void main() {
  testWidgets('login screen renders and validates', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const LoginScreen()),
    );

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    // Submitting empty should surface validation errors, not hit the network.
    await tester.tap(find.text('Sign In'));
    await tester.pump();

    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  testWidgets('splash signs in directly, without asking for a role',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const SplashScreen()),
    );

    expect(find.text('Classroom Observation'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    // The form, with no role step in between and nothing role-specific on it.
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.text('Select your role to continue'), findsNothing);
  });
}
