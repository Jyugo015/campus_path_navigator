import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AppUser {
  final String uid;
  final String umId;
  final String role;
  final String? displayName;
  final String? faculty;
  final String? photoUrl;

  const AppUser({
    required this.uid,
    required this.umId,
    required this.role,
    this.displayName,
    this.faculty,
    this.photoUrl,
  });

  factory AppUser.fromDoc(String uid, Map<String, dynamic> data) => AppUser(
        uid: uid,
        umId: data['umId'] as String? ?? '',
        role: data['role'] as String? ?? 'Student',
        displayName: data['displayName'] as String?,
        faculty: data['faculty'] as String?,
        photoUrl: data['photoUrl'] as String?,
      );
}

class AuthService {
  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseFirestore.instance;

  // Guest mode is tracked locally (no Firebase anonymous auth needed). It lasts
  // only for the running session — a relaunch starts signed-out, so guests are
  // never auto-resumed.
  static bool _guestMode = false;

  static User? get currentUser => _auth.currentUser;
  static bool get isSignedIn => _auth.currentUser != null;
  static bool get isStaff =>
      fromEmail(_auth.currentUser?.email ?? '').$2 == 'Staff';
  static bool get isGuest => _guestMode || (_auth.currentUser?.isAnonymous ?? false);
  static Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Constructs the UM email from UM ID + role.
  // Student → umId@siswa.um.edu.my
  // Staff   → umId@um.edu.my
  static String toEmail(String umId, String role) {
    final id = umId.toLowerCase().trim();
    return role == 'Staff' ? '$id@um.edu.my' : '$id@siswa.um.edu.my';
  }

  static Future<void> sendPasswordResetEmail(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  // Sign in only — does NOT auto-create accounts.
  static Future<void> signIn(String umId, String password, String role) async {
    _guestMode = false;
    await _auth.signInWithEmailAndPassword(
      email: toEmail(umId, role),
      password: password,
    );
    await ensureProfile(); // back-fill users/{uid} for older accounts
  }

  // Explicit sign-up — creates account and saves profile to Firestore.
  static Future<void> signUp(
      String umId, String password, String role) async {
    _guestMode = false;
    final cred = await _auth.createUserWithEmailAndPassword(
      email: toEmail(umId, role),
      password: password,
    );
    await _db.collection('users').doc(cred.user!.uid).set({
      'umId': umId.toUpperCase().trim(),
      'role': role,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Guest / Visitor mode — local-only, no Firebase account created.
  static Future<void> signInAsGuest() async {
    _guestMode = true;
  }

  static Future<void> signOut() async {
    _guestMode = false;
    await _auth.signOut();
  }

  // Profile recovered from the signed-in Firebase account, for users whose
  // Firestore users/{uid} doc is missing — accounts made before signUp wrote
  // one, or created straight in the Firebase console. Without this the whole
  // profile UI (UM ID, role, the Edit Profile button) silently blanks out.
  static AppUser _profileFromAuth(User user) {
    final (umId, role) = fromEmail(user.email ?? '');
    return AppUser(
      uid: user.uid,
      umId: umId,
      role: role,
      displayName: user.displayName,
      photoUrl: user.photoURL,
    );
  }

  /// Inverse of [toEmail]: recovers (umId, role) from a UM address.
  static (String, String) fromEmail(String email) {
    final at = email.indexOf('@');
    if (at <= 0) return ('', 'Student');
    final domain = email.substring(at + 1).toLowerCase();
    return (
      email.substring(0, at).toUpperCase(),
      domain == 'um.edu.my' ? 'Staff' : 'Student',
    );
  }

  // Creates users/{uid} from the auth account when it's missing, so older
  // accounts self-heal on their next sign-in. Never fatal to signing in.
  static Future<void> ensureProfile() async {
    final user = _auth.currentUser;
    if (user == null || isGuest) return;
    try {
      final ref = _db.collection('users').doc(user.uid);
      if ((await ref.get()).exists) return;
      final p = _profileFromAuth(user);
      await ref.set({
        'umId': p.umId,
        'role': p.role,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // Offline or rules deny the write — the auth fallback still covers the UI.
    }
  }

  static Future<AppUser?> fetchProfile() async {
    final user = _auth.currentUser;
    if (user == null || isGuest) return null;
    try {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists) return AppUser.fromDoc(user.uid, doc.data()!);
    } catch (_) {
      // fall through to the auth-derived profile
    }
    return _profileFromAuth(user);
  }

  // Updates editable profile fields in Firestore (merge — keeps umId/role).
  static Future<void> updateProfile({
    String? displayName,
    String? faculty,
    String? photoUrl,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || isGuest) return;
    final data = <String, dynamic>{
      if (displayName != null) 'displayName': displayName.trim(),
      'faculty': ?faculty,
      'photoUrl': ?photoUrl,
    };
    if (data.isNotEmpty) {
      await _db.collection('users').doc(uid).set(data, SetOptions(merge: true));
    }
  }

  // Re-authenticates with the current password, then updates to the new one.
  // Throws FirebaseAuthException (e.g. wrong-password) for the UI to handle.
  static Future<void> changePassword(
      String currentPassword, String newPassword) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw FirebaseAuthException(code: 'no-user');
    }
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);
    await user.updatePassword(newPassword);
  }

  static Stream<AppUser?> profileStream() {
    return _auth.authStateChanges().asyncExpand((user) {
      if (user == null || user.isAnonymous || _guestMode) {
        return Stream.value(null);
      }
      return _profileFor(user);
    });
  }

  // Emits the auth-derived profile immediately, then whatever Firestore has.
  // A missing doc or a denied/offline read keeps the fallback rather than
  // collapsing to null, so the UI never loses the user's identity.
  static Stream<AppUser?> _profileFor(User user) async* {
    final fallback = _profileFromAuth(user);
    yield fallback;
    yield* _db
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .map((doc) =>
            doc.exists ? AppUser.fromDoc(user.uid, doc.data()!) : fallback)
        .handleError((Object _) {});
  }
}
