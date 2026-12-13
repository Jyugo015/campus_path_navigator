// Generated from android/app/google-services.json
// Project: campus-path-navigator
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions? get currentPlatform {
    if (kIsWeb) throw UnsupportedError('Web not configured.');
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        // FlutterFire loads the configuration bundled in GoogleService-Info.plist.
        return null;
      default:
        throw UnsupportedError(
            'DefaultFirebaseOptions are not available for ${defaultTargetPlatform.name}.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAjp46v81CJ7gig9Q-eEjftwpvboDNnx7c',
    appId: '1:729144196135:android:9ef274ec57ad2df6ece202',
    messagingSenderId: '729144196135',
    projectId: 'campus-path-navigator',
    storageBucket: 'campus-path-navigator.firebasestorage.app',
  );
}
