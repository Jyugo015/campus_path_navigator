import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/services/auth_service.dart';

/// [AuthService.fromEmail] backs the fallback profile used when a signed-in
/// user has no Firestore users/{uid} doc — without it the profile card blanks
/// out and the Edit Profile button disappears.
void main() {
  test('fromEmail inverts toEmail', () {
    for (final (id, role) in [('23005012', 'Student'), ('abc123', 'Staff')]) {
      final (gotId, gotRole) = AuthService.fromEmail(
          AuthService.toEmail(id, role));
      expect(gotId, id.toUpperCase());
      expect(gotRole, role);
    }
  });

  test('staff domain maps to Staff, siswa to Student', () {
    expect(AuthService.fromEmail('u2100001@um.edu.my').$2, 'Staff');
    expect(AuthService.fromEmail('u2100001@siswa.um.edu.my').$2, 'Student');
  });

  test('degenerate emails do not throw', () {
    expect(AuthService.fromEmail(''), ('', 'Student'));
    expect(AuthService.fromEmail('@um.edu.my'), ('', 'Student'));
    expect(AuthService.fromEmail('nodomain'), ('', 'Student'));
  });
}
