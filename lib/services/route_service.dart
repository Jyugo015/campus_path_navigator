import 'dart:convert';
import 'package:http/http.dart' as http;
import 'location_service.dart'; // UserPosition typedef
import '../mapbox_local.dart';
import '../models/location.dart';
import '../models/travel_mode.dart';

const mapboxToken = String.fromEnvironment(
  'MAPBOX_TOKEN',
  defaultValue: localMapboxToken,
);

/// Route distance/time for walking and driving; list previews default to walking.
class RouteService {
  static Future<({int meters, int minutes})?> walkingRoute(
    UserPosition from,
    double toLat,
    double toLon,
  ) => route(from, toLat, toLon);

  /// Single destination using the selected travel mode.
  /// Returns null on failure; never substitutes walking time for driving.
  static Future<({int meters, int minutes})?> route(
    UserPosition from,
    double toLat,
    double toLon, {
    TravelMode mode = TravelMode.walk,
    http.Client? client,
  }) async {
    final uri = Uri.parse(
      'https://api.mapbox.com/directions/v5/mapbox/${mode.profile}'
      '/${from.lon},${from.lat};$toLon,$toLat'
      '?access_token=$mapboxToken',
    );
    try {
      final res = await (client == null ? http.get(uri) : client.get(uri))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final routes = json.decode(res.body)['routes'] as List<dynamic>;
      if (routes.isEmpty) return null;
      final r = routes[0] as Map<String, dynamic>;
      return (
        meters: (r['distance'] as num).round(),
        minutes: ((r['duration'] as num) / 60).ceil().clamp(1, 1 << 30),
      );
    } catch (_) {
      return null;
    }
  }

  /// Many destinations in one batch via the Matrix API (max 24 destinations
  /// per request). Returns a map keyed by location id; any missing entry means
  /// the caller should fall back to a straight-line estimate for that location.
  static Future<Map<String, ({int meters, int minutes})>> walkingMatrix(
    UserPosition from,
    List<CampusLocation> dests,
  ) async {
    final out = <String, ({int meters, int minutes})>{};
    for (var i = 0; i < dests.length; i += 24) {
      final end = (i + 24) > dests.length ? dests.length : (i + 24);
      final batch = dests.sublist(i, end);

      final coords = StringBuffer('${from.lon},${from.lat}');
      for (final d in batch) {
        coords.write(';${d.longitude},${d.latitude}');
      }

      final uri = Uri.parse(
        'https://api.mapbox.com/directions-matrix/v1/mapbox/walking/$coords'
        '?sources=0&annotations=distance,duration&access_token=$mapboxToken',
      );

      try {
        final res = await http.get(uri).timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) continue;
        final body = json.decode(res.body) as Map<String, dynamic>;
        // distances[0] / durations[0] = [self, d1, d2, ...]
        final dist = (body['distances'] as List<dynamic>)[0] as List<dynamic>;
        final dur = (body['durations'] as List<dynamic>)[0] as List<dynamic>;
        for (var j = 0; j < batch.length; j++) {
          final m = dist[j + 1];
          final s = dur[j + 1];
          if (m == null || s == null) continue;
          out[batch[j].id] = (
            meters: (m as num).round(),
            minutes: ((s as num) / 60).ceil().clamp(1, 1 << 30),
          );
        }
      } catch (_) {
        // Leave this batch out — caller falls back to straight-line.
      }
    }
    return out;
  }
}
