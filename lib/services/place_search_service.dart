import 'dart:convert';
import 'package:http/http.dart' as http;

// Uses OpenStreetMap Nominatim — free, no API key, and far better POI coverage
// for Malaysia than Mapbox Geocoding (which has almost no MY landmark data).
// Usage policy: send a descriptive User-Agent, max ~1 request/second.
// Our 600 ms search debounce keeps us well within that limit.

class PlaceResult {
  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;

  const PlaceResult({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
  });
}

class PlaceSearchService {
  // Bias results toward UM / Klang Valley with a viewbox, but don't restrict
  // hard so users can still find places anywhere in Malaysia.
  static const _viewbox = '101.40,3.30,101.90,2.90'; // minLon,maxLat,maxLon,minLat

  static Future<List<PlaceResult>> search(String query) async {
    if (query.trim().length < 2) return [];

    final encoded = Uri.encodeComponent(query.trim());
    final uri = Uri.parse(
      'https://nominatim.openstreetmap.org/search'
      '?q=$encoded'
      '&format=json'
      '&countrycodes=my'
      '&viewbox=$_viewbox'
      '&addressdetails=1'
      '&limit=6',
    );

    try {
      final response = await http.get(
        uri,
        headers: {'User-Agent': 'UMNav/1.0 (UM student project)'},
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) return [];

      final data = json.decode(response.body) as List<dynamic>;

      return data.map((item) {
        final m = item as Map<String, dynamic>;
        final displayName = m['display_name'] as String? ?? '';
        // First chunk before the first comma is the place name; the rest is address.
        final commaIdx = displayName.indexOf(',');
        final name = commaIdx > 0
            ? displayName.substring(0, commaIdx).trim()
            : displayName;
        final address = commaIdx > 0
            ? displayName.substring(commaIdx + 1).trim()
            : '';

        return PlaceResult(
          id: '${m['place_id']}',
          name: name,
          address: address,
          latitude: double.parse(m['lat'] as String),
          longitude: double.parse(m['lon'] as String),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
