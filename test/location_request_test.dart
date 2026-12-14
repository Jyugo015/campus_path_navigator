import 'package:campus_path_navigator/services/location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

class _LocationFake extends GeolocatorPlatform {
  int attempts = 0;

  @override
  Future<bool> isLocationServiceEnabled() async {
    if (++attempts == 1) throw StateError('Temporary service failure');
    return true;
  }

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 3.12,
    longitude: 101.65,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  test(
    'simultaneous tabs share one request and can retry after failure',
    () async {
      final original = GeolocatorPlatform.instance;
      addTearDown(() => GeolocatorPlatform.instance = original);
      final fake = _LocationFake();
      GeolocatorPlatform.instance = fake;
      final first = LocationService.getPosition();
      final second = LocationService.getPosition();
      expect(await first, isNull);
      expect(await second, isNull);
      expect(fake.attempts, 1);
      expect(await LocationService.getPosition(), (lat: 3.12, lon: 101.65));
      expect(fake.attempts, 2);
    },
  );
}
