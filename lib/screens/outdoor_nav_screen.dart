import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:http/http.dart' as http;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import '../app_theme.dart';
import '../models/location.dart';
import '../models/travel_mode.dart';
import '../widgets/travel_mode_selector.dart';
import '../services/auth_service.dart';
import '../services/location_service.dart';
import '../services/favorites_service.dart';
import '../data/indoor_graph_data.dart' show indoorGraphs;
import '../services/route_service.dart' show mapboxToken;
import 'ar_screen.dart' show ArNavArgs;
import '../services/navigation_settings.dart';

// Same public token as MapboxOptions.setAccessToken() in main.dart
const _kToken = mapboxToken;

class OutdoorNavArgs {
  final CampusLocation destination;
  final TravelMode mode;
  const OutdoorNavArgs(this.destination, this.mode);
}

class OutdoorNavScreen extends StatefulWidget {
  final CampusLocation destination;
  final TravelMode initialMode;
  const OutdoorNavScreen({
    super.key,
    required this.destination,
    this.initialMode = TravelMode.walk,
  });

  @override
  State<OutdoorNavScreen> createState() => _OutdoorNavScreenState();
}

class _OutdoorNavScreenState extends State<OutdoorNavScreen> {
  late TravelMode _mode;
  int _requestId = 0;
  DateTime? _lastRouteRequest;
  bool _routeBusy = false;
  Position? _drivingEndpoint;
  Future<void> _lineQueue = Future.value();
  MapboxMap? _mapboxMap;
  StreamSubscription<geo.Position>? _positionStream;
  PolylineAnnotationManager? _polylineManager;
  CircleAnnotationManager? _circleManager;
  CircleAnnotation? _destPin;

  // User's current GPS coordinates; start near UM main gate as fallback
  double _userLat = 3.1185;
  double _userLon = 101.6530;
  double _lastHeading = 0; // GPS travel direction; updated only when moving

  // Guards to avoid double-fetching
  bool _gpsFetched = false;
  bool _hasRealFix = false; // a genuine fix, not the campus fallback coords
  bool _routeFetched = false;

  // Live navigation state
  bool _followMode = true; // camera follows user like Google Maps
  bool _arrived = false; // true once within ~20 m of destination
  DateTime? _lastCamMove; // throttles follow-mode camera animations
  double? _lastFetchLat; // where the route was last re-fetched
  double? _lastFetchLon;

  String _nextInstruction = 'Getting your location…';
  String _etaText = '-- min';
  String _distanceText = '';

  /// How close counts as "at the building" for the AR prompt. Wide because
  /// an indoor GPS fix can be tens of metres out.
  static const double _arPromptRadiusMeters = 80;

  // AR proximity banner — shown once when near an indoor destination
  bool _arBannerVisible = false;
  bool _arBannerDismissed = false;

  // ── Lifecycle ────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    NavigationSettings.arEnabled.addListener(_onNavigationSettingsChanged);
    _initLocation();
  }

  @override
  void dispose() {
    NavigationSettings.arEnabled.removeListener(_onNavigationSettingsChanged);
    _requestId++;
    _positionStream?.cancel();
    super.dispose();
  }

  void _onNavigationSettingsChanged() {
    if (!mounted) return;
    if (!NavigationSettings.arEnabled.value) {
      setState(() => _arBannerVisible = false);
    } else {
      _maybeShowArBanner();
    }
  }

  // ── Location / GPS ───────────────────────────────────────────────────────

  Future<void> _initLocation() async {
    final serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _onGPSReady();
      return;
    }

    var perm = await geo.Geolocator.checkPermission();
    if (perm == geo.LocationPermission.denied) {
      perm = await geo.Geolocator.requestPermission();
    }
    if (perm == geo.LocationPermission.denied ||
        perm == geo.LocationPermission.deniedForever) {
      _onGPSReady();
      return;
    }

    try {
      final pos = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      _userLat = pos.latitude;
      _userLon = pos.longitude;
      _hasRealFix = true;
      _onGPSReady();
      _startTracking();
    } catch (_) {
      _onGPSReady();
    }
  }

  void _onGPSReady() {
    if (!mounted) return;
    _gpsFetched = true;
    // The AR prompt used to live ONLY inside the position stream, which has
    // distanceFilter: 3 — so it needed the user to physically move 3 m before
    // it could ever fire. Pressing Navigate while already standing at (or
    // inside) the building produced no movement, no stream event and no
    // prompt. Evaluate it on the first fix too.
    _maybeShowArBanner();
    if (_mapboxMap != null && !_routeFetched) {
      _fetchAndDrawRoute();
    }
  }

  /// Offer the indoor AR handoff once the user is near a destination whose
  /// building has an indoor map.
  ///
  /// The radius is generous on purpose: indoors, GPS error routinely exceeds
  /// the building itself, so a tight threshold would hide the prompt exactly
  /// where it is needed most.
  void _maybeShowArBanner() {
    if (!NavigationSettings.arEnabled.value) return;
    if (_mode == TravelMode.drive) return;
    if (_arBannerDismissed || _arBannerVisible || !mounted) return;
    if (!widget.destination.isIndoor) return;
    if (!indoorGraphs.containsKey(widget.destination.building)) return;
    if (!_hasRealFix) return;
    final remaining = geo.Geolocator.distanceBetween(
      _userLat,
      _userLon,
      widget.destination.latitude,
      widget.destination.longitude,
    );
    if (remaining <= _arPromptRadiusMeters) {
      setState(() => _arBannerVisible = true);
    }
  }

  void _startTracking() {
    _positionStream?.cancel();
    _positionStream =
        geo.Geolocator.getPositionStream(
          locationSettings: const geo.LocationSettings(
            accuracy: geo.LocationAccuracy.high,
            distanceFilter:
                3, // 3 m reduces GPS noise without losing responsiveness
          ),
        ).listen((pos) async {
          if (!mounted) return;
          _userLat = pos.latitude;
          _userLon = pos.longitude;
          _hasRealFix = true;
          if (pos.speed > 0.3) _lastHeading = pos.heading;

          // Only drive the camera while following. Each animation is allowed to
          // finish before the next one starts — overlapping flyTo calls restart the
          // easing mid-flight, which is what makes the map judder.
          final now = DateTime.now();
          final animationIdle =
              _lastCamMove == null ||
              now.difference(_lastCamMove!) >
                  const Duration(milliseconds: 1100);
          if (_followMode && !_arrived && _mapboxMap != null && animationIdle) {
            _lastCamMove = now;
            _mapboxMap!.flyTo(
              CameraOptions(
                center: Point(
                  coordinates: Position(pos.longitude, pos.latitude),
                ),
                bearing: _lastHeading,
              ),
              MapAnimationOptions(duration: 1000),
            );
          }

          // Ensure the destination pin exists.
          await _ensureMarkers();

          // Remaining straight-line distance to the destination.
          final remaining = geo.Geolocator.distanceBetween(
            _userLat,
            _userLon,
            widget.destination.latitude,
            widget.destination.longitude,
          );

          final arrivalDistance =
              _mode == TravelMode.drive && _drivingEndpoint != null
              ? geo.Geolocator.distanceBetween(
                  _userLat,
                  _userLon,
                  _drivingEndpoint!.lat.toDouble(),
                  _drivingEndpoint!.lng.toDouble(),
                )
              : remaining;
          // Arrival detection — clear the route line and stop following so the map
          // no longer circles/re-routes once you're on top of the destination.
          if (arrivalDistance <= 20 &&
              !_arrived &&
              (_mode == TravelMode.walk || _drivingEndpoint != null)) {
            _arrived = true;
            _requestId++;
            _followMode = false;
            await _polylineManager?.deleteAll();
            if (mounted) {
              setState(() {
                _nextInstruction = _mode == TravelMode.drive
                    ? 'Driving route reached. Park before switching to Walk.'
                    : 'You have arrived';
                _etaText = 'Arrived';
                _distanceText = '0 m';
              });
            }
          }

          // Re-fetch the walking route every ~25 m of movement so the blue line
          // trims to the remaining path (and ETA/instruction stay accurate).
          final movedSinceFetch = (_lastFetchLat == null)
              ? 999.0
              : geo.Geolocator.distanceBetween(
                  _lastFetchLat!,
                  _lastFetchLon!,
                  _userLat,
                  _userLon,
                );
          if (!_arrived &&
              !_routeBusy &&
              movedSinceFetch > _mode.refreshDistance &&
              (_lastRouteRequest == null ||
                  now.difference(_lastRouteRequest!).inSeconds >=
                      _mode.refreshSeconds)) {
            _lastFetchLat = _userLat;
            _lastFetchLon = _userLon;
            await _refreshRoute();
          }

          _maybeShowArBanner();
        });
  }

  // ── Map callbacks ────────────────────────────────────────────────────────

  Future<void> _onMapCreated(MapboxMap map) async {
    _mapboxMap = map;
    await map.compass.updateSettings(CompassSettings(enabled: false));
    await map.location.updateSettings(
      LocationComponentSettings(
        enabled: true,
        puckBearingEnabled: true,
        puckBearing: PuckBearing.HEADING,
      ),
    );
    if (_gpsFetched && !_routeFetched) {
      await _fetchAndDrawRoute();
    }
  }

  // White rounded bookmark button matching the nav top-bar chips. Live-reflects
  // saved state and toggles the destination in/out of favorites.
  Widget _buildFavoriteButton() {
    return StreamBuilder<List<String>>(
      stream: FavoritesService.favoritedIds,
      initialData: FavoritesService.currentIds,
      builder: (context, snapshot) {
        final saved = (snapshot.data ?? []).contains(widget.destination.id);
        return GestureDetector(
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            final nowSaved = await FavoritesService.toggle(widget.destination);
            messenger.showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 1),
                content: Text(
                  nowSaved ? 'Saved to favorites' : 'Removed from favorites',
                ),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              saved ? Icons.bookmark : Icons.bookmark_outline,
              color: saved ? AppTheme.primaryBlue : AppTheme.primaryNavy,
              size: 20,
            ),
          ),
        );
      },
    );
  }

  // The user grabbed the map — hand camera control over to them. Without this,
  // the next GPS tick flies the camera back to the puck and fights the drag,
  // which reads as the map "shaking". Tapping the recenter button resumes.
  void _onUserPanned(MapContentGestureContext _) {
    if (!_followMode) return;
    _followMode = false;
    if (mounted) setState(() {});
  }

  // Recenters the camera on the user, zoomed in and tilted toward the
  // destination — like tapping the navigation arrow in Google Maps.
  Future<void> _recenterOnUser() async {
    if (_mapboxMap == null) return;
    _followMode = true;
    _lastCamMove = DateTime.now();
    if (mounted) setState(() {});
    await _mapboxMap!.flyTo(
      CameraOptions(
        center: Point(coordinates: Position(_userLon, _userLat)),
        zoom: 17.5,
        bearing: _lastHeading,
        pitch: 55.0,
      ),
      MapAnimationOptions(duration: 900),
    );
  }

  // ── Directions API ───────────────────────────────────────────────────────

  // Initial route fetch + camera framing (runs once when the map is ready).
  Future<void> _fetchAndDrawRoute() async {
    if (_mapboxMap == null || _routeFetched) return;
    _routeFetched = true;
    _lastFetchLat = _userLat;
    _lastFetchLon = _userLon;

    await _refreshRoute();

    // Initial overview camera centred on the user.
    await _mapboxMap!.setCamera(
      CameraOptions(
        center: Point(coordinates: Position(_userLon, _userLat)),
        zoom: 15.5,
      ),
    );
  }

  // Fetches the walking route from the user's CURRENT position to the
  // destination, then redraws the polyline + updates ETA / distance /
  // instruction. Safe to call repeatedly while the user walks — this is what
  // makes the blue line trim and the ETA tick down like Google Maps.
  Future<void> _refreshRoute() async {
    if (_mapboxMap == null) return;
    final request = ++_requestId;
    final mode = _mode;
    _lastRouteRequest = DateTime.now();
    _routeBusy = true;
    if (!_hasRealFix) {
      setState(() {
        _etaText = 'Location unavailable';
        _nextInstruction = 'Enable location to calculate a route';
      });
      _routeBusy = false;
      return;
    }

    final uri = Uri.parse(
      'https://api.mapbox.com/directions/v5/mapbox/${mode.profile}'
      '/$_userLon,$_userLat'
      ';${widget.destination.longitude},${widget.destination.latitude}'
      '?geometries=geojson&steps=true&language=en&access_token=$_kToken',
    );

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (!mounted || request != _requestId || _arrived) return;
      _routeBusy = false;
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>;

        if (routes.isNotEmpty) {
          final route = routes[0] as Map<String, dynamic>;

          final coords = (route['geometry']['coordinates'] as List<dynamic>)
              .map(
                (c) =>
                    Position((c as List<dynamic>)[0] as double, c[1] as double),
              )
              .toList();

          _drivingEndpoint = mode == TravelMode.drive && coords.isNotEmpty
              ? coords.last
              : null;
          final duration = (route['duration'] as num).toInt();
          final distance = (route['distance'] as num).toInt();
          final steps = route['legs'][0]['steps'] as List<dynamic>;
          final firstInstruction = steps.isNotEmpty
              ? steps[0]['maneuver']['instruction'] as String
              : 'Head to ${widget.destination.name}';

          if (mounted && !_arrived) {
            setState(() {
              _etaText = LocationService.formatTravelTime(
                (duration / 60).ceil(),
              );
              _distanceText = distance >= 1000
                  ? '${(distance / 1000).toStringAsFixed(1)} km'
                  : '$distance m';
              _nextInstruction = firstInstruction;
            });
          }

          await _drawRoute(coords, request);
          await _ensureMarkers();
          return;
        }
      }
    } catch (_) {}

    if (!mounted || request != _requestId || _arrived) return;
    _routeBusy = false;
    _drivingEndpoint = null;
    await _drawRoute([], request);
    if (!mounted || request != _requestId) return;
    if (mode == TravelMode.drive) {
      setState(() {
        _etaText = 'Route unavailable';
        _distanceText = '';
        _nextInstruction = 'Unable to get a driving route. Tap Retry.';
      });
      return;
    }
    // Fallback if the API call fails — straight-line estimate.
    if (mounted && !_arrived) {
      final straight = geo.Geolocator.distanceBetween(
        _userLat,
        _userLon,
        widget.destination.latitude,
        widget.destination.longitude,
      ).round();
      setState(() {
        _nextInstruction = 'Estimated walking time — route unavailable';
        _etaText = LocationService.formatTravelTime((straight / 80).ceil());
        _distanceText = straight >= 1000
            ? '${(straight / 1000).toStringAsFixed(1)} km'
            : '$straight m';
      });
    }
    await _ensureMarkers();
  }

  // ── Annotations ──────────────────────────────────────────────────────────

  Future<void> _drawRoute(List<Position> coords, int request) {
    _lineQueue = _lineQueue.catchError((Object _) {}).then((_) async {
      if (!mounted || _mapboxMap == null || request != _requestId || _arrived) {
        return;
      }
      _polylineManager ??= await _mapboxMap!.annotations
          .createPolylineAnnotationManager();
      if (!mounted || request != _requestId || _arrived) return;
      await _polylineManager!.deleteAll();
      if (coords.isEmpty || !mounted || request != _requestId || _arrived) {
        return;
      }
      await _polylineManager!.create(
        PolylineAnnotationOptions(
          geometry: LineString(coordinates: coords),
          lineColor: 0xFF1565C0,
          lineWidth: 6,
        ),
      );
    });
    return _lineQueue;
  }

  Future<void> _changeMode(TravelMode mode) async {
    if (mode == _mode) return;
    final request = ++_requestId;
    setState(() {
      _mode = mode;
      _drivingEndpoint = null;
      _arrived = false;
      _followMode = true;
      _arBannerVisible = false;
      _arBannerDismissed = false;
      _routeBusy = false;
      _etaText = 'Calculating…';
      _distanceText = '';
      _nextInstruction = 'Finding a ${mode.label.toLowerCase()} route…';
    });
    await _drawRoute([], request);
    if (!mounted || request != _requestId) return;
    await _refreshRoute();
    if (mounted) _maybeShowArBanner();
  }

  // Creates the destination pin once; user position is shown by the SDK puck.
  Future<void> _ensureMarkers() async {
    if (_mapboxMap == null) return;
    _circleManager ??= await _mapboxMap!.annotations
        .createCircleAnnotationManager();

    _destPin ??= await _circleManager!.create(
      CircleAnnotationOptions(
        geometry: Point(
          coordinates: Position(
            widget.destination.longitude,
            widget.destination.latitude,
          ),
        ),
        circleColor: 0xFFFFBF00,
        circleRadius: 10.0,
        circleStrokeColor: 0xFFFFFFFF,
        circleStrokeWidth: 3.0,
      ),
    );
  }

  // ── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Full-screen live Mapbox map — Standard style (bright, readable)
          MapWidget(
            key: const ValueKey('navMap'),
            cameraOptions: CameraOptions(
              center: Point(coordinates: Position(_userLon, _userLat)),
              zoom: 15.5,
            ),
            styleUri: MapboxStyles.STANDARD,
            onMapCreated: _onMapCreated,
            onScrollListener: _onUserPanned,
          ),

          // Top bar + instruction card
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back button + title
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.arrow_back,
                            color: AppTheme.primaryNavy,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Text(
                          'UM Nav',
                          style: TextStyle(
                            color: AppTheme.primaryNavy,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Save / favorite toggle (hidden for guests)
                      if (!AuthService.isGuest) _buildFavoriteButton(),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Turn instruction card
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryNavy,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.turn_left,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'NEXT STEP',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _nextInstruction,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── AR proximity banner ─────────────────────────────────────
          // Slides up from above the bottom sheet when user is within 50 m.
          AnimatedPositioned(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            bottom: _arBannerVisible ? 240 : -160,
            left: 16,
            right: 16,
            child: _ArProximityBanner(
              buildingName: widget.destination.building,
              onStartAr: () {
                if (!NavigationSettings.arEnabled.value) return;
                setState(() => _arBannerVisible = false);
                Navigator.pushNamed(
                  context,
                  '/ar',
                  arguments: ArNavArgs(
                    location: widget.destination,
                    fromHandoff: true,
                  ),
                );
              },
              onDismiss: () => setState(() {
                _arBannerVisible = false;
                _arBannerDismissed = true;
              }),
            ),
          ),

          // Recenter / navigate button — floats just above the bottom sheet,
          // like the Google Maps locate arrow. Taps recenter & tilt toward dest.
          Positioned(
            right: 20,
            bottom: 215,
            child: GestureDetector(
              onTap: _recenterOnUser,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  // Filled while following; outlined once the user has panned
                  // away, hinting that a tap snaps the camera back.
                  color: _followMode ? AppTheme.primaryNavy : Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  _followMode ? Icons.navigation : Icons.navigation_outlined,
                  color: _followMode ? Colors.white : AppTheme.primaryNavy,
                  size: 26,
                ),
              ),
            ),
          ),

          // Bottom info sheet
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.primaryNavy,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 20,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    child: TravelModeSelector(
                      value: _mode,
                      onChanged: _changeMode,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_etaText == 'Route unavailable' ||
                      _etaText == 'Location unavailable')
                    TextButton(
                      onPressed: () {
                        if (_hasRealFix) {
                          _refreshRoute();
                        } else {
                          _routeFetched = false;
                          _initLocation();
                        }
                      },
                      child: const Text(
                        'Retry',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  Text(
                    _etaText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    _distanceText.isNotEmpty
                        ? '$_distanceText  •  ${widget.destination.name}'
                        : widget.destination.name,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Animated banner that slides up when the user is within 50 m of an indoor
// building, prompting them to switch from outdoor map to indoor AR mode.
class _ArProximityBanner extends StatelessWidget {
  final String buildingName;
  final VoidCallback onStartAr;
  final VoidCallback onDismiss;

  const _ArProximityBanner({
    required this.buildingName,
    required this.onStartAr,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          // Icon badge
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.primaryNavy,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.view_in_ar, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          // Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppTheme.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'YOU\'RE NEARBY',
                      style: TextStyle(
                        color: AppTheme.success,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Switch to Indoor AR?',
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  buildingName,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Action buttons
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: onStartAr,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryNavy,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Start AR',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: onDismiss,
                child: Text(
                  'Dismiss',
                  style: TextStyle(
                    color: AppTheme.textSecondary.withValues(alpha: 0.7),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
