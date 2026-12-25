import 'package:flutter/material.dart';

import '../theme.dart';
import 'login_screen.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  /// Straight to the form. Which role someone holds is on their user record,
  /// so asking them to pick one first only offered them a way to get it wrong.
  Future<void> _openLogin(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kNavy,
      body: Stack(
        children: [
          const _BackgroundDecoration(),
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 3),
                const _Branding(),
                const Spacer(flex: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => _openLogin(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: kNavy,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Sign In'),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Secure · Role-based access',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundDecoration extends StatelessWidget {
  const _BackgroundDecoration();

  @override
  Widget build(BuildContext context) {
    final circle = BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: 0.05),
    );

    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: -90,
            right: -110,
            child: Container(height: 300, width: 300, decoration: circle),
          ),
          Positioned(
            bottom: -140,
            left: -120,
            child: Container(height: 340, width: 340, decoration: circle),
          ),
          Positioned(
            bottom: 60,
            left: 24,
            child: Icon(
              Icons.menu_book_rounded,
              size: 92,
              color: Colors.white.withValues(alpha: 0.06),
            ),
          ),
        ],
      ),
    );
  }
}

class _Branding extends StatelessWidget {
  const _Branding();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 76,
          width: 76,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(Icons.menu_book_rounded, size: 38, color: kNavy),
        ),
        const SizedBox(height: 26),
        const Text(
          'Classroom Observation',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'CLASSROOM OBSERVATION SYSTEM',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(3, (i) {
            final active = i == 0;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              height: 3,
              width: active ? 26 : 18,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: active ? 0.9 : 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        ),
      ],
    );
  }
}

