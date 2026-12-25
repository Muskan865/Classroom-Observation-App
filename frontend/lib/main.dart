import 'package:flutter/material.dart';

import 'screens/coordinator_dashboard.dart';
import 'screens/home_screen.dart';
import 'screens/observer_dashboard.dart';
import 'screens/splash_screen.dart';
import 'screens/teacher_dashboard.dart';
import 'services/auth_service.dart';
import 'services/network_retry.dart';
import 'services/server_warmup.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Ahead of both bootstrap and routing, so the free-tier backend is already
  // waking whether this session ends up on the login screen or is restored
  // straight into a dashboard. Neither startup nor the splash waits on it.
  warmUpServer();

  AuthService.instance.bootstrap();
  runApp(const ClassroomObservationApp());
}

class ClassroomObservationApp extends StatelessWidget {
  const ClassroomObservationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Classroom Observation',
      theme: appTheme,
      debugShowCheckedModeBanner: false,
      // Above the navigator, so the banner covers every route, sheets and
      // pushed screens included, without each screen having to show it.
      builder: (context, child) =>
          _ServerWakeBanner(child: child ?? const SizedBox.shrink()),
      home: const _AuthGate(),
    );
  }
}

/// Shows [serverWakeStatus] as a slim strip along the top of the app while a
/// request is waiting for the free-tier backend to wake up, and nothing at
/// all otherwise.
class _ServerWakeBanner extends StatelessWidget {
  const _ServerWakeBanner({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        ValueListenableBuilder<String?>(
          valueListenable: serverWakeStatus,
          builder: (context, status, _) {
            if (status == null) return const SizedBox.shrink();
            return Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Material(
                color: const Color(0xE6202533),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            status,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;
        if (auth.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!auth.isLoggedIn) return const SplashScreen();

        // The stored role is `supervisor`; "Observer" is the product wording.
        // Any role the app does not know still falls back to the placeholder.
        switch (auth.user!.role) {
          case 'coordinator':
            return const CoordinatorDashboard();
          case 'teacher':
            return const TeacherDashboard();
          case 'supervisor':
            return const ObserverDashboard();
          default:
            return const HomeScreen();
        }
      },
    );
  }
}
