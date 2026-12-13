import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import '../app_theme.dart';
import '../data/floor_plan_data.dart';
import '../data/indoor_graph_data.dart';
import '../models/location.dart';
import '../models/travel_mode.dart';
import '../widgets/travel_mode_selector.dart';
import 'outdoor_nav_screen.dart';
import '../services/location_service.dart';
import '../services/route_service.dart';
import '../widgets/indoor_3d_map_widget.dart';
import '../widgets/indoor_floors_view.dart';
import '../services/favorites_service.dart';
import '../services/auth_service.dart';
import '../services/navigation_settings.dart';

class BuildingDetailScreen extends StatefulWidget {
  final CampusLocation location;

  const BuildingDetailScreen({super.key, required this.location});

  @override
  State<BuildingDetailScreen> createState() => _BuildingDetailScreenState();
}

class _BuildingDetailScreenState extends State<BuildingDetailScreen> {
  StreamSubscription<geo.Position>? _positionStream;

  // Real walking route from Mapbox (matches the outdoor navigation screen).
  ({int meters, int minutes})? _route;
  double? _lastFetchLat;
  double? _lastFetchLon;
  bool _gpsUnavailable = false;
  TravelMode _mode = TravelMode.walk;
  UserPosition? _currentPosition;
  int _requestId = 0;
  bool _routeFailed = false;
  DateTime? _lastRouteRequest;

  @override
  void initState() {
    super.initState();
    NavigationSettings.arEnabled.addListener(_onNavigationSettingsChanged);
    _loadPosition();
  }

  @override
  void dispose() {
    NavigationSettings.arEnabled.removeListener(_onNavigationSettingsChanged);
    _positionStream?.cancel();
    super.dispose();
  }

  void _onNavigationSettingsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPosition() async {
    // Instant start with the last cached position so the value appears fast.
    final last = await LocationService.getLastKnown();
    if (last != null && mounted) _refreshRoute(last);
    // Then request permission and get a fresh, precise fix.
    final pos = await LocationService.getPosition();
    if (!mounted) return;
    setState(() => _gpsUnavailable = pos == null && last == null);
    if (pos != null) {
      _refreshRoute(pos);
      // Then subscribe to live updates so distance/time refresh as user moves.
      _startTracking();
    }
  }

  void _startTracking() {
    _positionStream =
        geo.Geolocator.getPositionStream(
          locationSettings: const geo.LocationSettings(
            accuracy: geo.LocationAccuracy.high,
            distanceFilter: 5, // metres before a new update fires
          ),
        ).listen((pos) {
          if (!mounted) return;
          final next = (lat: pos.latitude, lon: pos.longitude);

          // Re-fetch the Mapbox route only after moving > 25 m to limit API calls.
          final movedSinceFetch = (_lastFetchLat == null)
              ? 999.0
              : geo.Geolocator.distanceBetween(
                  _lastFetchLat!,
                  _lastFetchLon!,
                  next.lat,
                  next.lon,
                );
          _currentPosition = next;
          if (movedSinceFetch > _mode.refreshDistance &&
              (_lastRouteRequest == null ||
                  DateTime.now().difference(_lastRouteRequest!).inSeconds >=
                      _mode.refreshSeconds)) {
            _refreshRoute(next);
          }
        });
  }

  // Fetches the real walking route distance/time from Mapbox.
  Future<void> _refreshRoute(UserPosition from) async {
    _currentPosition = from;
    final request = ++_requestId;
    _lastRouteRequest = DateTime.now();
    _lastFetchLat = from.lat;
    _lastFetchLon = from.lon;
    final result = await RouteService.route(
      from,
      widget.location.latitude,
      widget.location.longitude,
      mode: _mode,
    );
    if (!mounted || request != _requestId) return;
    setState(() {
      _route = result;
      _routeFailed = result == null;
    });
  }

  bool get _hasFloorPlan =>
      buildingFloorPlans.containsKey(widget.location.building);

  // Floor range string e.g. "Ground – Level 2"
  String get _floorRangeLabel {
    final floors = buildingFloorPlans[widget.location.building];
    if (floors == null || floors.isEmpty) return widget.location.floorLabel;
    if (floors.length == 1) return floors.first.label;
    return '${floors.first.label} – ${floors.last.label}';
  }

  // Null until the Mapbox route (or its straight-line fallback) has resolved.
  ({int meters, int minutes})? get _distance => _route;

  // ── AR indoor navigation availability ──────────────────────────────────
  // The destination is AR-navigable only if it maps to a node in an
  // authored indoor graph (specific rooms like Lecture Hall 1 / Micro Lab 1,
  // not whole buildings or outdoor POIs).
  bool get _arNavigable => resolveIndoorDestination(widget.location.id) != null;

  // Distance to the destination in meters, or null when GPS is completely
  // unavailable.
  int? get _arDistanceMeters {
    if (_route != null) return _route!.meters;
    if (_lastFetchLat != null) {
      return LocationService.compute(
        _lastFetchLat!,
        _lastFetchLon!,
        widget.location.latitude,
        widget.location.longitude,
      ).meters;
    }
    return null;
  }

  // AR entry activates within kArProximityMeters of the building. With no
  // GPS at all we allow it — indoors GPS is often unavailable and the in-AR
  // start picker ("where are you?") is the safety net. Far away (at home,
  // another faculty) the button greys out and points the user to outdoor
  // navigation instead.
  bool get _arEnabled {
    if (!NavigationSettings.arEnabled.value) return false;
    if (_mode == TravelMode.drive || !_arNavigable) return false;
    if (kArIgnoreProximity) return true;
    final d = _arDistanceMeters;
    return d == null || d <= kArProximityMeters;
  }

  @override
  Widget build(BuildContext context) {
    final loc = widget.location;
    final d = _distance;
    // Distance/time display: real value once loaded, '…' while loading,
    // '—' when GPS is unavailable.
    final distStr = d != null
        ? LocationService.formatDistance(d.meters)
        : (_gpsUnavailable || _routeFailed ? '—' : '…');
    final timeStr = d != null
        ? LocationService.formatTravelTime(d.minutes)
        : (_gpsUnavailable || _routeFailed ? '—' : '…');

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        slivers: [
          // ── Hero image header ──────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            backgroundColor: AppTheme.primaryNavy,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new,
                color: Colors.white,
                size: 20,
              ),
              onPressed: () => Navigator.pop(context),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Background: image or gradient fallback
                  if (loc.imageUrl != null && loc.imageUrl!.isNotEmpty)
                    Image.network(
                      loc.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => _gradientFallback(),
                    )
                  else
                    _gradientFallback(),

                  // Dark gradient overlay for text readability
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC000000)],
                        stops: [0.35, 1.0],
                      ),
                    ),
                  ),

                  // Title overlay (bottom of image)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            // Floor range label
                            if (_hasFloorPlan)
                              Text(
                                _floorRangeLabel,
                                style: TextStyle(
                                  color: AppTheme.warning,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            else
                              Text(
                                loc.floorLabel,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          loc.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          loc.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Main content ───────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (loc.isOffCampus) ...[
                    _InfoRow(
                      icon: Icons.location_city_outlined,
                      text: loc.category == LocationCategory.accommodation
                          ? 'Off-campus · UM-managed accommodation'
                          : 'Off-campus · UM accommodation site',
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (loc.accessNotes.isNotEmpty) ...[
                    _InfoRow(icon: Icons.info_outline, text: loc.accessNotes),
                    const SizedBox(height: 12),
                  ],
                  if (loc.sourceUrl.isNotEmpty) ...[
                    const Text(
                      'Mapped location; the exact entrance has not been verified.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      'Map data © OpenStreetMap contributors (ODbL)\n${loc.sourceUrl}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TravelModeSelector(
                    value: _mode,
                    onChanged: (mode) {
                      if (mode == _mode) return;
                      setState(() {
                        _mode = mode;
                        _route = null;
                        _routeFailed = false;
                        _requestId++;
                      });
                      if (_currentPosition != null) {
                        _refreshRoute(_currentPosition!);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_routeFailed)
                    const Text(
                      'Route unavailable. Try again or select another travel mode.',
                    ),
                  // Distance / Time / Save action row
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ActionTile(
                          icon: Icons.near_me_outlined,
                          label: 'DISTANCE',
                          value: distStr,
                        ),
                        const SizedBox(width: 12),
                        _ActionTile(
                          icon: _mode == TravelMode.walk
                              ? Icons.directions_walk
                              : Icons.directions_car,
                          label: 'TIME',
                          value: timeStr,
                        ),
                        if (!AuthService.isGuest) ...[
                          const SizedBox(width: 12),
                          _SaveTile(location: loc),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Indoor 3D Map section (Block A and Block B only)
                  if (_hasFloorPlan) ...[
                    const Text(
                      'Indoor Map',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap a floor level to explore rooms',
                      style: TextStyle(
                        color: AppTheme.textSecondary.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFF),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFDDE3EE),
                          width: 1,
                        ),
                      ),
                      child: indoorGraphs.containsKey(loc.building)
                          ? IndoorFloorsView(
                              graph: indoorGraphs[loc.building]!,
                              destination: resolveIndoorDestination(
                                loc.id,
                              )?.node,
                            )
                          : Indoor3DMapWidget(
                              building: loc.building,
                              initialFloor: loc.floor.clamp(0, 2),
                            ),
                    ),
                    const SizedBox(height: 28),
                  ],

                  // Accessibility info
                  _InfoRow(
                    icon: !loc.accessibilityVerified
                        ? Icons.help_outline
                        : loc.isAccessible
                        ? Icons.accessible
                        : Icons.not_accessible,
                    text: !loc.accessibilityVerified
                        ? 'Wheelchair access not yet verified'
                        : loc.isAccessible
                        ? 'Wheelchair accessible'
                        : 'Not accessible',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),

      // ── Navigation buttons (fixed at bottom) ──────────────────────────────
      // Outdoor "Start Navigation" always available. When the destination is
      // AR-navigable, an "AR Indoor" button appears alongside it — enabled
      // near the building, greyed with a hint when far away.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _arNavigable
                        ? OutlinedButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              '/navigate',
                              arguments: OutdoorNavArgs(loc, _mode),
                            ),
                            icon: const Icon(Icons.navigation, size: 20),
                            label: const Text(
                              'Navigate',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.primaryNavy,
                              side: const BorderSide(
                                color: AppTheme.primaryNavy,
                              ),
                              minimumSize: const Size(0, 56),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          )
                        : ElevatedButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              '/navigate',
                              arguments: OutdoorNavArgs(loc, _mode),
                            ),
                            icon: const Icon(Icons.navigation, size: 20),
                            label: const Text(
                              'Start Navigation',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryNavy,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 56),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                  ),
                  if (_arNavigable) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _arEnabled
                            ? () => Navigator.pushNamed(
                                context,
                                '/ar',
                                arguments: loc,
                              )
                            : null,
                        icon: const Icon(Icons.view_in_ar, size: 20),
                        label: const Text(
                          'AR Indoor',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryNavy,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppTheme.chipBackground,
                          disabledForegroundColor: AppTheme.textSecondary,
                          minimumSize: const Size(0, 56),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (_arNavigable && !_arEnabled) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 14,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        !NavigationSettings.arEnabled.value
                            ? 'AR Navigation is turned off. Enable it in Profile.'
                            : _mode == TravelMode.drive
                            ? 'Park and switch to Walk before using indoor AR.'
                            : 'Get closer to ${loc.building} to use AR — or tap Navigate to walk there first',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Gradient used when no building photo is available
Widget _gradientFallback() => Container(
  decoration: const BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1A4A7A), Color(0xFF0D2754)],
    ),
  ),
);

// ── Action tile (Distance / Time) ─────────────────────────────────────────────

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppTheme.primaryBlue, size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                color: AppTheme.primaryNavy,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Save tile (reacts to saved state via stream) ──────────────────────────────

class _SaveTile extends StatelessWidget {
  final CampusLocation location;

  const _SaveTile({required this.location});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<String>>(
      stream: FavoritesService.favoritedIds,
      initialData: FavoritesService.currentIds,
      builder: (context, snapshot) {
        final saved = (snapshot.data ?? []).contains(location.id);

        final bgColor = saved ? AppTheme.primaryNavy : const Color(0xFFF1F5F9);
        final iconColor = saved ? Colors.white : AppTheme.primaryBlue;
        final textColor = saved ? Colors.white : AppTheme.textSecondary;
        final icon = saved ? Icons.bookmark : Icons.bookmark_border;
        final label = saved ? 'SAVED' : 'SAVE';

        return Expanded(
          child: GestureDetector(
            onTap: () => FavoritesService.toggle(location),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: iconColor, size: 22),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Info row (accessibility / hours) ──────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppTheme.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
