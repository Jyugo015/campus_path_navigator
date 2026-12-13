import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../app_theme.dart';

class StartupScreen extends StatelessWidget {
  final bool hasError;
  final VoidCallback? onRetry;
  const StartupScreen({super.key, this.hasError = false, this.onRetry});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.backgroundLight,
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/branding/um_nav_logo_transparent.png',
                width: 200,
                height: 210,
                fit: BoxFit.contain,
                semanticLabel: 'UM Nav',
              ).animate().fadeIn(duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : 500.ms),
              const SizedBox(height: 32),
              if (!hasError) ...[
                const CircularProgressIndicator(color: AppTheme.primaryNavy),
                const SizedBox(height: 20),
                const Text(
                  'Loading UM Nav…',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ] else ...[
                const Text(
                  'Unable to start UM Nav. Please try again.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
