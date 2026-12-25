import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:classroom_observation_app/screens/login_screen.dart';
import 'package:classroom_observation_app/screens/teacher_dashboard.dart';
import 'package:classroom_observation_app/services/api_client.dart';
import 'package:classroom_observation_app/services/auth_service.dart';
import 'package:classroom_observation_app/services/teacher_dashboard_service.dart';
import 'package:classroom_observation_app/services/network_retry.dart';
import 'package:classroom_observation_app/theme.dart';

/// Drives the real cold-start retry loop through the real widgets, with every
/// request failing the way a sleeping Render dyno fails.
void main() {
  testWidgets('login surfaces the waking message, then a clean error',
      (tester) async {
    var attempts = 0;
    final client = MockClient((_) async {
      attempts++;
      throw const SocketException('Connection reset by peer');
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(theme: appTheme, home: const LoginScreen()),
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'pw');
      await tester.tap(find.text('Sign In'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));

      expect(attempts, 1, reason: 'first attempt should have run');
      expect(find.text('Waking up server, please wait...'), findsOneWidget);

      for (final delay in kRetryBackoff) {
        await tester.pump(delay);
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();

      expect(attempts, kMaxAttempts, reason: 'should stop at kMaxAttempts');
      expect(find.text('Waking up server, please wait...'), findsNothing);
      expect(
        find.text('Cannot reach the server. Check your connection.'),
        findsOneWidget,
        reason: 'the raw SocketException must not reach the user',
      );
    }, () => client);
  });

  testWidgets('dashboard first load shows the waking message under the spinner',
      (tester) async {
    var dashboardCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/dashboard/teacher')) dashboardCalls++;
      throw const SocketException('Connection reset by peer');
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(theme: appTheme, home: const TeacherDashboard()),
      );
      await tester.pump(const Duration(milliseconds: 1));

      expect(dashboardCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      expect(find.text('Waking up server, please wait...'), findsOneWidget);

      for (final delay in kRetryBackoff) {
        await tester.pump(delay);
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();

      expect(dashboardCalls, kMaxAttempts);
      expect(find.text('Waking up server, please wait...'), findsNothing);
      expect(
        find.text('Cannot reach the server. Check your connection.'),
        findsOneWidget,
      );
    }, () => client);
  });

  test('a real server response is not retried', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(
        '{"success":false,"message":"Invalid credentials"}',
        400,
        headers: {'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      await expectLater(
        AuthService.instance.login('a@b.com', 'wrong'),
        throwsA(isA<Exception>()),
      );
      expect(calls, 1, reason: '400 means the server is awake — do not retry');
    }, () => client);
  });

  testWidgets('a refresh without onStatus also rides out a cold start',
      (tester) async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      throw const SocketException('Connection reset by peer');
    });

    await http.runWithClient(() async {
      Object? error;
      TeacherDashboardService.instance.fetch().then<void>(
            (_) {},
            onError: (Object e) => error = e,
          );
      await tester.pump(const Duration(milliseconds: 1));

      expect(calls, 1);
      expect(
        serverWakeStatus.value,
        'Waking up server, please wait...',
        reason: 'with no screen message of its own, the app banner shows it',
      );

      for (final delay in kRetryBackoff) {
        await tester.pump(delay);
        await tester.pump(const Duration(milliseconds: 1));
      }

      expect(calls, kMaxAttempts);
      expect(error, isA<ApiException>());
      expect(serverWakeStatus.value, isNull,
          reason: 'the banner clears once the last retry gives up');
    }, () => client);
  });

  test('a 502 from a waking server is retried, then the answer used',
      () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      if (calls == 1) return http.Response('<html>starting</html>', 502);
      return http.Response(
        '{"success":true,"data":{"ok":true}}',
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await http.runWithClient(() async {
      final data = await withServerWakeRetry(
        () => ApiClient.instance.get('/anything', retry: false),
        backoff: const [Duration.zero],
      );
      expect(data['ok'], true);
      expect(calls, 2);
    }, () => client);
  });

  testWidgets('a hung connection times out and is retried', (tester) async {
    // The Render failure that has no error to catch: the socket is accepted
    // but nothing ever comes back. Only kRequestTimeout breaks the deadlock.
    var attempts = 0;
    final client = MockClient((_) {
      attempts++;
      return Completer<http.Response>().future; // never completes
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(theme: appTheme, home: const LoginScreen()),
      );
      await tester.enterText(find.byType(TextFormField).at(0), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'pw');
      await tester.tap(find.text('Sign In'));
      await tester.pump();

      expect(attempts, 1);
      expect(find.text('Waking up server, please wait...'), findsNothing,
          reason: 'nothing has failed yet — the request is still hanging');

      // Ride out the per-attempt ceiling.
      await tester.pump(kRequestTimeout);
      await tester.pump(const Duration(milliseconds: 1));

      expect(find.text('Waking up server, please wait...'), findsOneWidget);

      for (final delay in kRetryBackoff) {
        await tester.pump(delay);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump(kRequestTimeout);
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();

      expect(attempts, kMaxAttempts);
      // Login bypasses ApiClient, so it maps the timeout itself; the raw
      // "TimeoutException after 0:00:20.000000: Future not completed" must
      // never reach the form.
      expect(
        find.text('The server took too long to respond.'),
        findsOneWidget,
      );
      expect(find.textContaining('TimeoutException'), findsNothing);
    }, () => client);
  });
}
