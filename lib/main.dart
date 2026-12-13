import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'app_theme.dart';
import 'screens/startup_screen.dart';
import 'data/anchor_photos.dart';
import 'data/campus_data.dart';
import 'data/indoor_graph_data.dart';
import 'firebase_options.dart';
import 'models/location.dart';
import 'models/timetable_entry.dart';
import 'services/auth_service.dart';
import 'services/poi_service.dart';
import 'services/navigation_settings.dart';
import 'services/route_service.dart' show mapboxToken;
import 'widgets/ar_navigation_gate.dart';
import 'screens/welcome_screen.dart';
import 'screens/login_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/outdoor_nav_screen.dart';
import 'screens/ar_screen.dart';
import 'screens/timetable_screen.dart';
import 'screens/import_timetable_screen.dart';
import 'screens/edit_class_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StartupApp());
}

Future<void> initializeCampusApp() async {
  await NavigationSettings.load();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  await loadAnchorPhotos(); // which stairwells/entrances have a photo
  debugValidateIndoorGraphs(); // sanity-check indoor nav graphs (debug only)
  if (!mapboxToken.startsWith('pk.')) {
    throw StateError('Provide a public Mapbox token with --dart-define=MAPBOX_TOKEN=pk.…');
  }
  MapboxOptions.setAccessToken(mapboxToken);
  _syncPoisOnceSignedIn();
}

class StartupApp extends StatefulWidget {
  const StartupApp({super.key});
  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> {
  late Future<void> _initialization;
  @override
  void initState() {
    super.initState();
    _initialization = initializeCampusApp();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _initialization,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return const CampusPathNavigatorApp();
      }
      return MaterialApp(
        title: 'UM Nav',
        theme: AppTheme.lightTheme,
        debugShowCheckedModeBanner: false,
        home: StartupScreen(
          hasError: snapshot.hasError,
          onRetry: () =>
              setState(() => _initialization = initializeCampusApp()),
        ),
      );
    },
  );
}

/// Pushes the hardcoded locations into Firestore the first time a real user
/// signs in. It cannot run at cold start: there is no authenticated user yet,
/// so the batch write is rejected by the security rules and (being a
/// fire-and-forget future) fails without a trace.
void _syncPoisOnceSignedIn() {
  var done = false;
  AuthService.authStateChanges.listen((user) async {
    if (user == null || user.isAnonymous || done) return;
    done = true;
    try {
      final (created, renamed) = await PoiService.syncBuiltIns(allLocations);
      debugPrint('POI sync: $created created, $renamed renamed');
    } catch (e) {
      done = false; // let the next sign-in retry
      debugPrint('POI sync FAILED (check Firestore rules for /pois): $e');
    }
  });
}

class CampusPathNavigatorApp extends StatelessWidget {
  const CampusPathNavigatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UM Nav',
      theme: AppTheme.lightTheme,
      debugShowCheckedModeBanner: false,
      initialRoute: '/',
      onGenerateRoute: (settings) {
        if ((settings.name == '/timetable' ||
                settings.name?.startsWith('/timetable/') == true) &&
            AuthService.isStaff) {
          return MaterialPageRoute(builder: (_) => const ShellScreen());
        }
        switch (settings.name) {
          case '/':
            return MaterialPageRoute(builder: (_) => const AuthGate());
          case '/login':
            return MaterialPageRoute(builder: (_) => const LoginScreen());
          case '/home':
            return MaterialPageRoute(builder: (_) => const ShellScreen());
          case '/navigate':
            final args = settings.arguments;
            return MaterialPageRoute(
              builder: (_) => args is OutdoorNavArgs
                  ? OutdoorNavScreen(
                      destination: args.destination,
                      initialMode: args.mode,
                    )
                  : OutdoorNavScreen(destination: args as CampusLocation),
            );
          case '/ar':
            // Accepts ArNavArgs; plain CampusLocation kept for compatibility.
            final args = settings.arguments;
            final navArgs = args is ArNavArgs
                ? args
                : ArNavArgs(location: args as CampusLocation);
            return MaterialPageRoute(
              builder: (_) => ArNavigationGate(
                builder: (_) => ARIndoorScreen(
                  destination: navArgs.location,
                  fromHandoff: navArgs.fromHandoff,
                ),
              ),
            );
          case '/timetable':
            return MaterialPageRoute(builder: (_) => const TimetableScreen());
          case '/timetable/import':
            return MaterialPageRoute(
              builder: (_) => const ImportTimetableScreen(),
            );
          case '/timetable/edit':
            // Optional TimetableEntry argument switches this to edit mode.
            final entry = settings.arguments;
            return MaterialPageRoute(
              builder: (_) => EditClassScreen(
                editEntry: entry is TimetableEntry ? entry : null,
              ),
            );
          default:
            return MaterialPageRoute(builder: (_) => const AuthGate());
        }
      },
    );
  }
}

// Resolves the launch destination from the persisted Firebase auth state:
// real accounts resume straight into the app, guests/signed-out users see
// the welcome screen.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const StartupScreen();
        }
        final user = snapshot.data;
        // Auto-resume only real accounts; guests/anonymous return to welcome.
        if (user != null && !user.isAnonymous) return const ShellScreen();
        return const WelcomeScreen();
      },
    );
  }
}
