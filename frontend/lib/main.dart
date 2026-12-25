import 'package:flutter/material.dart';

import 'screens/coordinator_dashboard.dart';
import 'screens/home_screen.dart';
import 'screens/observer_dashboard.dart';
import 'screens/splash_screen.dart';
import 'screens/teacher_dashboard.dart';
import 'services/auth_service.dart';
import 'services/server_warmup.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Ahead of both bootstrap and routing, so the free-tier backend is already
  // waking whether this session ends up on the login screen or is restored
  // straight into a dashboard. Neither startup nor the splash waits on it.
  warmUpServer();

  AuthService.instance.bootstrap();
  runApp(const BridgeSchoolApp());
}

class BridgeSchoolApp extends StatelessWidget {
  const BridgeSchoolApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bridge School',
      theme: appTheme,
      debugShowCheckedModeBanner: false,
      home: const _AuthGate(),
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
