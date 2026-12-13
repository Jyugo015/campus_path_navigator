import 'package:flutter/material.dart';

import '../services/navigation_settings.dart';

/// Keeps the camera and AR sensors from starting when AR is disabled.
class ArNavigationGate extends StatelessWidget {
  final WidgetBuilder builder;
  const ArNavigationGate({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: NavigationSettings.arEnabled,
    builder: (context, enabled, _) => enabled
        ? builder(context)
        : Scaffold(
            appBar: AppBar(title: const Text('AR Navigation')),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'AR Navigation is turned off. Enable it in Profile to use indoor AR guidance.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
  );
}
