import 'package:flutter/material.dart';

import '../app_theme.dart';

enum AppInformation { terms, privacy }

class AppInformationScreen extends StatelessWidget {
  final AppInformation information;
  const AppInformationScreen({super.key, required this.information});

  static const _terms = <(String, String)>[
    (
      'Using UM Nav',
      'UM Nav helps you discover campus locations, plan journeys, save places '
          'and organise your class timetable. Guest access is available; account '
          'features require you to sign in.',
    ),
    (
      'Navigation and campus access',
      'Routes, travel times, room locations and accessibility information may '
          'be incomplete or change. Follow campus signs, access restrictions and '
          'staff instructions. Check your surroundings before following guidance.',
    ),
    (
      'Indoor AR guidance',
      'Indoor AR is available for supported destinations. Its guidance depends '
          'on the starting position and device sensors and can drift. Stop in a '
          'safe place to check your screen, and do not use AR while driving. '
          'You can turn AR Navigation off in Profile.',
    ),
    (
      'Your account and content',
      'Keep your sign-in details secure. Only upload profile photos and '
          'timetable information you are entitled to use. Review imported classes '
          'and matched rooms before saving them.',
    ),
    (
      'Availability',
      'Maps, route calculations and cloud account features need an internet '
          'connection and depend on external services. UM Nav is not an emergency '
          'service; use campus assistance or emergency services when needed.',
    ),
  ];

  static const _privacy = <(String, String)>[
    (
      'Account and saved information',
      'Firebase Authentication manages sign-in. Your UM ID, role and profile '
          'details are stored in Cloud Firestore. Saved locations and timetable '
          'entries are stored under your account so they can be retrieved when '
          'you sign in.',
    ),
    (
      'Location and maps',
      'With your permission, UM Nav uses your device location to show nearby '
          'places and calculate routes. Route requests send your start and '
          'destination coordinates to Mapbox. Searches for external places are '
          'sent to OpenStreetMap Nominatim. Map and photo providers receive network '
          'requests when their content loads.',
    ),
    (
      'Camera and motion sensors',
      'Indoor AR uses the camera preview and motion or heading sensors for '
          'on-device guidance. The AR feature does not upload the camera preview. '
          'Turning AR Navigation off prevents AR guidance from opening; device '
          'camera permissions can also be changed in system settings.',
    ),
    (
      'Photos and timetable files',
      'A profile photo you choose to upload is sent to Cloudinary, and its '
          'image link is saved with your profile. Timetable files are parsed on '
          'your device; the entries you confirm are saved to your account.',
    ),
    (
      'Your controls',
      'You can edit your profile, remove saved places, and edit or delete '
          'timetable entries in the app. AR Navigation preferences are stored on '
          'this device and apply to guests and signed-in users. You can revoke '
          'location and camera permissions through your device settings. Logging '
          'out does not delete cloud account data.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isTerms = information == AppInformation.terms;
    final sections = isTerms ? _terms : _privacy;
    return Scaffold(
      appBar: AppBar(
        title: Text(isTerms ? 'Terms of Service' : 'Privacy Policy'),
      ),
      backgroundColor: AppTheme.backgroundLight,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final section in sections) ...[
            Text(
              section.$1,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryNavy,
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              section.$2,
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}
