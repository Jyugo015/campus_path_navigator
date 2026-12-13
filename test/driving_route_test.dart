import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:campus_path_navigator/models/travel_mode.dart';
import 'package:campus_path_navigator/services/route_service.dart';
import 'package:campus_path_navigator/services/location_service.dart';
import 'package:campus_path_navigator/widgets/travel_mode_selector.dart';

void main() {
  test(
    'driving requests traffic-aware roads and uses returned duration',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, contains('/mapbox/driving-traffic/'));
        expect(request.url.path, contains('103.76,1.49;101.71,3.15'));
        return http.Response(
          jsonEncode({
            'routes': [
              {'distance': 330000, 'duration': 14341},
            ],
          }),
          200,
        );
      });
      final result = await RouteService.route(
        (lat: 1.49, lon: 103.76),
        3.15,
        101.71,
        mode: TravelMode.drive,
        client: client,
      );
      expect(result, (meters: 330000, minutes: 240));
      expect(LocationService.formatTravelTime(result!.minutes), '4 hr');
      client.close();
    },
  );
  test('default mode remains walking', () async {
    final client = MockClient((request) async {
      expect(request.url.path, contains('/mapbox/walking/'));
      return http.Response('{"routes":[{"distance":500,"duration":361}]}', 200);
    });
    expect(
      await RouteService.route(
        (lat: 3.12, lon: 101.65),
        3.13,
        101.66,
        client: client,
      ),
      (meters: 500, minutes: 7),
    );
    client.close();
  });
  test('no route and API failure do not produce a driving estimate', () async {
    for (final response in [
      http.Response('{"routes":[]}', 200),
      http.Response('unavailable', 503),
    ]) {
      final client = MockClient((_) async => response);
      expect(
        await RouteService.route(
          (lat: 3.12, lon: 101.65),
          3.13,
          101.66,
          mode: TravelMode.drive,
          client: client,
        ),
        isNull,
      );
      client.close();
    }
  });
  testWidgets('mode selector can switch Drive and back to Walk', (
    tester,
  ) async {
    var mode = TravelMode.walk;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TravelModeSelector(
              value: mode,
              onChanged: (value) => setState(() => mode = value),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Drive'));
    await tester.pumpAndSettle();
    expect(mode, TravelMode.drive);
    await tester.tap(find.text('Walk'));
    await tester.pumpAndSettle();
    expect(mode, TravelMode.walk);
  });
}
