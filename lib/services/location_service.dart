import 'dart:math';
import 'package:geolocator/geolocator.dart' as geo;

typedef UserPosition = ({double lat, double lon});

class LocationService {
  static Future<UserPosition?>? _pending;

  /// Requests permission and returns the user's current GPS position.
  /// Returns null if permission is denied or location is unavailable.
  static Future<UserPosition?> getPosition() =>
      _pending ??= _readPosition().whenComplete(() => _pending = null);

  // Explore and Saved mount together. Share the native permission request.
  static Future<UserPosition?> _readPosition() async {
    try {
      return await _getAuthorizedPosition();
    } catch (error) {
      return null;
    }
  }

  static Future<UserPosition?> _getAuthorizedPosition() async {
    if (!await geo.Geolocator.isLocationServiceEnabled()) { return null; }

    var perm = await geo.Geolocator.checkPermission();
    if (perm == geo.LocationPermission.denied) {
      perm = await geo.Geolocator.requestPermission();
    }
    if (perm == geo.LocationPermission.denied ||
        perm == geo.LocationPermission.deniedForever) {
      return null;
    }

    final pos = await geo.Geolocator.getCurrentPosition(
      locationSettings: const geo.LocationSettings(
        accuracy: geo.LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return (lat: pos.latitude, lon: pos.longitude);
  }

  /// Returns the last cached GPS position instantly (no fresh fix).
  /// Used to start route fetches immediately while a precise fix loads.
  static Future<UserPosition?> getLastKnown() async {
    try {
      final pos = await geo.Geolocator.getLastKnownPosition();
      return pos == null ? null : (lat: pos.latitude, lon: pos.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Computes straight-line distance (meters) and estimated walk time (minutes)
  /// between two GPS coordinates. Assumes walking speed of ~80 m/min (4.8 km/h).
  static ({int meters, int minutes}) compute(
    double fromLat,
    double fromLon,
    double toLat,
    double toLon,
  ) {
    final m =
        geo.Geolocator.distanceBetween(fromLat, fromLon, toLat, toLon).round();
    return (meters: m, minutes: max(1, (m / 80).ceil()));
  }

  /// Formats a journey duration without rounding away remaining minutes.
  static String formatTravelTime(int minutes) {
    final total = max(0, minutes);
    if (total < 60) return '$total min';
    final hours = total ~/ 60;
    final remainder = total % 60;
    return remainder == 0 ? '$hours hr' : '$hours hr $remainder min';
  }

  /// Formats meters for display: shows "m" under 1 km, "km" above.
  static String formatDistance(int meters) {
    if (meters < 1000) return '${meters}m';
    return '${(meters / 1000).toStringAsFixed(1)}km';
  }
}
