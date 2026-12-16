import 'dart:async';

import 'package:campus_path_navigator/screens/login_screen.dart';
import 'package:campus_path_navigator/screens/password_reset_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('login passes the current UM ID into reset', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, ' ABC123 ');
    await tester.ensureVisible(find.text('Forgot Password?'));
    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();
    expect(find.text('Send to: abc123@siswa.um.edu.my'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(PasswordResetDialog), findsNothing);
  });

  testWidgets(
    'validates ID, updates staff address and prevents duplicate sends',
    (tester) async {
      final pending = Completer<void>();
      final requests = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordResetDialog(
            initialId: '',
            initialRole: 'Student',
            sendReset: (email) {
              requests.add(email);
              return pending.future;
            },
          ),
        ),
      );
      final send = find.text('Send reset link');
      await tester.tap(send);
      await tester.pump();
      expect(requests, isEmpty);
      await tester.enterText(find.byType(TextFormField), 'abc@um.edu.my');
      await tester.tap(send);
      await tester.pump();
      expect(requests, isEmpty);
      await tester.enterText(find.byType(TextFormField), ' ABC ');
      await tester.tap(find.text('Student'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Staff').last);
      await tester.pumpAndSettle();
      expect(find.text('Send to: abc@um.edu.my'), findsOneWidget);
      await tester.tap(send);
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(requests, ['abc@um.edu.my']);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('Check your email'), findsOneWidget);
    },
  );

  testWidgets('allows retry without revealing unknown accounts', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordResetDialog(
          initialId: 'A123',
          initialRole: 'Student',
          sendReset: (email) async {
            expect(email, 'a123@siswa.um.edu.my');
            throw FirebaseAuthException(
              code: attempts++ == 0
                  ? 'network-request-failed'
                  : 'user-not-found',
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.textContaining('internet connection'), findsOneWidget);
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });
}
