import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../app_theme.dart';
import '../data/campus_data.dart';
import '../models/location.dart';
import '../services/location_service.dart';
import '../services/poi_service.dart';
import '../services/route_service.dart';
import 'building_detail_screen.dart';
import 'search_results_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> with WidgetsBindingObserver {
  bool _locating = false;
  int _requestId = 0;
  UserPosition? _userPos;
  List<CampusLocation> _firestorePois = [];

  // Real Mapbox walking distance/time per location id (matches the rest of the
  // app). Missing entries fall back to a straight-line estimate.
  Map<String, ({int meters, int minutes})> _routeCache = {};
  Timer? _routeDebounce;


  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUserPosition();
    // Subscribe to Firestore POIs added via the Add Location screen.
    PoiService.stream.listen((pois) {
      if (mounted) {
        setState(() => _firestorePois = pois);
        _fetchRoutes();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeDebounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_locating) {
      _loadUserPosition();
    }
  }

  Future<void> _loadUserPosition() async {
    if (_locating) return;
    setState(() => _locating = true);
    final last = await LocationService.getLastKnown()
        .timeout(const Duration(seconds: 2), onTimeout: () => null);
    if (!mounted) return;
    if (last != null && _userPos == null) _usePosition(last);
    var pos = await LocationService.getPosition();
    if (mounted && pos == null && _userPos == null) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (mounted) pos = await LocationService.getPosition();
    }
    if (!mounted) return;
    if (pos != null && pos != _userPos) _usePosition(pos);
    setState(() => _locating = false);
  }

  void _usePosition(UserPosition position) {
    setState(() {
      _userPos = position;
      _routeCache.clear();
    });
    _fetchRoutes(immediate: true);
  }

  // Fetches real Mapbox walking distances for the 4 nearby locations in a
  // single Matrix call. Immediate on first/position load; debounced otherwise
  // (e.g. Firestore POI bursts).
  void _fetchRoutes({bool immediate = false}) {
    _routeDebounce?.cancel();
    if (immediate) {
      _runFetch();
    } else {
      _routeDebounce = Timer(const Duration(milliseconds: 400), _runFetch);
    }
  }

  Future<void> _runFetch() async {
    final pos = _userPos;
    final nearby = _nearbyLocations;
    if (pos == null || nearby.isEmpty) return;
    final id = ++_requestId;
    final routes = await RouteService.walkingMatrix(pos, nearby);
    if (!mounted || id != _requestId || pos != _userPos) return;
    // Fill every nearby card so each resolves exactly once: real Mapbox
    // value if available, else a straight-line fallback.
    final filled = <String, ({int meters, int minutes})>{};
    for (final loc in nearby) {
      filled[loc.id] = routes[loc.id] ??
          LocationService.compute(
              pos.lat, pos.lon, loc.latitude, loc.longitude);
    }
    setState(() => _routeCache = {..._routeCache, ...filled});
  }

  // Merges hardcoded locations with Firestore-added ones.
  List<CampusLocation> get _allCombined {
    final firestoreIds = _firestorePois.map((p) => p.id).toSet();
    final base = allLocations.where((l) => !firestoreIds.contains(l.id)).toList();
    return [...base, ..._firestorePois];
  }

  // Returns the nearest locations sorted by real distance from the user.
  List<CampusLocation> get _nearbyLocations {
    final combined = _allCombined;
    if (_userPos == null) return combined.take(4).toList();
    final sorted = [...combined];
    sorted.sort((a, b) {
      final da = LocationService.compute(_userPos!.lat, _userPos!.lon, a.latitude, a.longitude).meters;
      final db = LocationService.compute(_userPos!.lat, _userPos!.lon, b.latitude, b.longitude).meters;
      return da.compareTo(db);
    });
    return sorted.take(4).toList();
  }

  List<Widget> _buildNearbyCards() {
    final nearby = _nearbyLocations;
    return nearby
        .map((loc) => _NearbyCard(
              location: loc,
              userPos: _userPos,
              routeOverride: _routeCache[loc.id],
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => BuildingDetailScreen(location: loc),
              )),
            ))
        .toList();
  }

  void _openSearch({String initial = ''}) {
    LocationCategory? cat;
    try { cat = LocationCategory.values.firstWhere((c) => c.label == initial); }
    catch (_) {}
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SearchResultsScreen(
          initialQuery: cat != null || initial == 'All' ? '' : initial,
          initialCategory: cat,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Padded section: header, search, filters, special locations title
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Welcome to UM Nav',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ).animate().fadeIn(delay: 100.ms, duration: 400.ms),
                        const SizedBox(height: 20),
                        // Search bar (tap-only, navigates to results)
                        GestureDetector(
                          onTap: () => _openSearch(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 15),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.search,
                                    color: AppTheme.textSecondary, size: 20),
                                const SizedBox(width: 10),
                                Text(
                                  'Search buildings, faculties, or spots...',
                                  style: TextStyle(
                                    color: AppTheme.textSecondary
                                        .withValues(alpha: 0.8),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ).animate().fadeIn(delay: 150.ms, duration: 400.ms),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'QUICK FILTERS',
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.3,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => _openSearch(initial: 'All'),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('View all'),
                                  SizedBox(width: 6),
                                  Icon(Icons.arrow_forward, size: 16),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _QuickFilterGrid(
                          onSelected: (category) =>
                              _openSearch(initial: category.label),
                        ).animate().fadeIn(delay: 200.ms, duration: 400.ms),
                        const SizedBox(height: 28),
                        // Special locations header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'UM Special Locations',
                              style: TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.chipBackground,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                'New Discovery',
                                style: TextStyle(
                                  color: AppTheme.primaryBlue,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ).animate().fadeIn(delay: 250.ms, duration: 400.ms),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                  // Featured card — full screen width, no horizontal padding
                  _FeaturedCard(
                    imageUrl: _allCombined
                            .firstWhere((location) => location.id == 'seven_eleven_um')
                            .imageUrl ??
                        allLocations
                            .firstWhere((location) => location.id == 'seven_eleven_um')
                            .imageUrl,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BuildingDetailScreen(
                          location: _allCombined.firstWhere(
                            (location) => location.id == 'seven_eleven_um',
                          ),
                        ),
                      ),
                    ),
                  ).animate().fadeIn(delay: 300.ms, duration: 500.ms),
                  const SizedBox(height: 12),
                  // Padded section: small cards, nearby section
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Two-column cards
                        Row(
                          children: [
                            Expanded(
                              child: _SmallCard(
                                name: 'Tasek Varsiti',
                                subtitle: 'UM Lake',
                                bgColor: const Color(0xFFE3F2FD),
                                icon: Icons.water_outlined,
                                iconColor: Colors.blue.shade700,
                                onTap: () => _openSearch(initial: 'Tasek Varsiti'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _SmallCard(
                                name: 'Quiet Zone 9',
                                subtitle: 'Underground Library',
                                bgColor: AppTheme.primaryNavy,
                                textColor: Colors.white,
                                icon: Icons.auto_awesome_outlined,
                                iconColor: Colors.white70,
                                onTap: () => _openSearch(initial: 'library'),
                              ),
                            ),
                          ],
                        ).animate().fadeIn(delay: 350.ms, duration: 500.ms),
                        const SizedBox(height: 24),
                        // Nearby section
                        const Text(
                          'Nearby',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_userPos == null)
                          if (_locating)
                            const Text('Finding your location…')
                          else
                            Row(children: [
                              const Expanded(child: Text('Location unavailable')),
                              TextButton.icon(
                                onPressed: _loadUserPosition,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retry'),
                              ),
                            ]),
                        ..._buildNearbyCards(),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickFilterGrid extends StatelessWidget {
  final ValueChanged<LocationCategory> onSelected;
  const _QuickFilterGrid({required this.onSelected});

  static const _items = [
    (LocationCategory.buildings, Icons.apartment_outlined),
    (LocationCategory.fsktm, Icons.computer_outlined),
    (LocationCategory.cafeterias, Icons.restaurant_outlined),
    (LocationCategory.parking, Icons.local_parking_outlined),
    (LocationCategory.facilities, Icons.local_library_outlined),
    (LocationCategory.accommodation, Icons.hotel_outlined),
  ];
  static const _labelStyle = TextStyle(
    color: AppTheme.primaryNavy,
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = (constraints.maxWidth - 12) / 2;
      // Measure wrapped labels with the user's text scaling. Every tile gets
      // the same height, even when Accommodation needs more than one line.
      var height = 56.0;
      for (final item in _items) {
        final painter = TextPainter(
          text: TextSpan(text: item.$1.label, style: _labelStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout(maxWidth: (width - 52).clamp(1.0, double.infinity));
        if (painter.height + 24 > height) height = painter.height + 24;
        painter.dispose();
      }
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final item in _items)
            SizedBox(
              width: width,
              height: height,
              child: Material(
                color: AppTheme.chipBackground,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelected(item.$1),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(item.$2, size: 20, color: AppTheme.primaryNavy),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              item.$1.label,
                              style: _labelStyle,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _FeaturedCard extends StatelessWidget {
  final VoidCallback onTap;
  final String? imageUrl;
  const _FeaturedCard({required this.onTap, this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 180,
        margin: const EdgeInsets.symmetric(horizontal: 20),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF007E4A), Color(0xFF005537)],
          ),
        ),
        child: Stack(
          children: [
            // Decorative circles
            Positioned(
              top: -20,
              right: -20,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              bottom: -30,
              right: 60,
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            if (imageUrl != null && imageUrl!.trim().isNotEmpty)
              Positioned.fill(
                child: Image.network(
                  imageUrl!,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, error, stackTrace) => const SizedBox.shrink(),
                ),
              ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xD9000000)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF58220),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'NEWLY OPENED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '7-Eleven UM',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Your new campus stop for snacks, coffee & essentials',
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
    );
  }
}

class _SmallCard extends StatelessWidget {
  final String name;
  final String subtitle;
  final Color bgColor;
  final Color? textColor;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _SmallCard({
    required this.name,
    required this.subtitle,
    required this.bgColor,
    this.textColor,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textCol = textColor ?? AppTheme.textPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 110,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: iconColor, size: 28),
            const Spacer(),
            Text(
              name,
              style: TextStyle(
                color: textCol,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                color: textCol.withValues(alpha: 0.65),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NearbyCard extends StatelessWidget {
  final CampusLocation location;
  final UserPosition? userPos;
  final VoidCallback onTap;
  // Real Mapbox walking route for this location, if already fetched.
  final ({int meters, int minutes})? routeOverride;

  const _NearbyCard({
    required this.location,
    required this.onTap,
    this.userPos,
    this.routeOverride,
  });

  IconData get _icon {
    switch (location.category) {
      case LocationCategory.fsktm:
        return Icons.science_outlined;
      case LocationCategory.cafeterias:
        return Icons.restaurant_outlined;
      case LocationCategory.buildings:
        return Icons.apartment_outlined;
      case LocationCategory.facilities:
        return Icons.local_library_outlined;
      case LocationCategory.accommodation:
        return Icons.hotel_outlined;
      case LocationCategory.parking:
        return Icons.local_parking_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.chipBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_icon, color: AppTheme.primaryBlue, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    location.name,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    location.floorLabel,
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            Builder(builder: (_) {
              // Show real Mapbox route once loaded; '…' while loading;
              // '—' when GPS is unavailable.
              final d = routeOverride;
              final distStr = d != null
                  ? LocationService.formatDistance(d.meters)
                  : (userPos == null ? '—' : '…');
              final minStr = d != null
                  ? '${d.minutes} min'
                  : (userPos == null ? '' : '…');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    distStr,
                    style: const TextStyle(
                      color: AppTheme.primaryNavy,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    minStr,
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 11),
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}
