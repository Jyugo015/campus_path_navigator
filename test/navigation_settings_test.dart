import 'package:campus_path_navigator/services/navigation_settings.dart';
import 'package:campus_path_navigator/widgets/ar_navigation_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await NavigationSettings.load();
  });

  test('AR defaults on and restores the saved setting on startup', () async {
    expect(NavigationSettings.arEnabled.value, isTrue);
    await NavigationSettings.setArEnabled(false);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ar_navigation_enabled'), isFalse);
    await NavigationSettings.load();
    expect(NavigationSettings.arEnabled.value, isFalse);

    // Simulate loading a different persisted value on a fresh startup.
    await prefs.setBool('ar_navigation_enabled', true);
    await NavigationSettings.load();
    expect(NavigationSettings.arEnabled.value, isTrue);
  });

  testWidgets('disabled AR never creates its screen and responds to changes', (
    tester,
  ) async {
    await NavigationSettings.setArEnabled(false);
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ArNavigationGate(
          builder: (_) {
            builds++;
            return const Scaffold(body: Text('AR camera screen'));
          },
        ),
      ),
    );
    expect(builds, 0);
    expect(find.textContaining('AR Navigation is turned off.'), findsOneWidget);

    await NavigationSettings.setArEnabled(true);
    await tester.pump();
    expect(find.text('AR camera screen'), findsOneWidget);
    expect(builds, 1);

    await NavigationSettings.setArEnabled(false);
    await tester.pump();
    expect(find.text('AR camera screen'), findsNothing);
    expect(find.textContaining('AR Navigation is turned off.'), findsOneWidget);
  });
}
