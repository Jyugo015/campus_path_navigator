import 'package:campus_path_navigator/screens/app_information_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final information in AppInformation.values) {
    testWidgets('${information.name} opens, scrolls and returns', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        AppInformationScreen(information: information),
                  ),
                ),
                child: const Text('Open information'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open information'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          information == AppInformation.terms
              ? 'Terms of Service'
              : 'Privacy Policy',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text(
          information == AppInformation.terms
              ? 'Availability'
              : 'Your controls',
        ),
        250,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open information'), findsOneWidget);
    });
  }
}
