import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../app_theme.dart';
import '../data/campus_data.dart';
import '../models/location.dart';
import '../services/auth_service.dart';
import '../services/favorites_service.dart';
import '../services/location_service.dart';
import '../services/place_search_service.dart';
import '../services/poi_service.dart';
import '../services/route_service.dart';
import 'building_detail_screen.dart';

class SearchResultsScreen extends StatefulWidget {
  final String initialQuery;
  final LocationCategory? initialCategory;
  const SearchResultsScreen({super.key, this.initialQuery = '', this.initialCategory});

  @override
  State<SearchResultsScreen> createState() => _SearchResultsScreenState();
}

class _SearchResultsScreenState extends State<SearchResultsScreen> {
  late TextEditingController _searchController;
  LocationCategory? _selectedCategory;
  List<CampusLocation> _results = [];
  List<PlaceResult> _mapboxResults = [];
  UserPosition? _userPos;
  List<CampusLocation> _firestorePois = [];
  Timer? _debounce;

  // Real Mapbox walking distance/time per location id (matches outdoor nav).
  // Missing entries fall back to a straight-line estimate.
  Map<String, ({int meters, int minutes})> _routeCache = {};
  Timer? _routeDebounce;

  final _categories = <(LocationCategory?, String)>[
    (null, 'All'),
    for (final c in LocationCategory.values) (c, c.label),
  ];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    if (widget.initialCategory != null) _selectedCategory = widget.initialCategory;
    _search(widget.initialQuery);
    _loadUserPosition();
    PoiService.stream.listen((pois) {
      if (mounted) {
        setState(() => _firestorePois = pois);
        _search(_searchController.text);
      }
    });
  }

  Future<void> _loadUserPosition() async {
    // Instant start with the last cached position so cards resolve fast.
    final last = await LocationService.getLastKnown();
    if (last != null && mounted) {
      setState(() => _userPos = last);
      _fetchRoutes(immediate: true);
    }
    // Then refine with a fresh, precise fix.
    final pos = await LocationService.getPosition();
    if (mounted) setState(() => _userPos = pos ?? last);
    _fetchRoutes(immediate: true);
  }


  @override
  void dispose() {
    _debounce?.cancel();
    _routeDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // Fetches real Mapbox walking distances for the current results (batched via
  // the Matrix API). Immediate on position load; debounced for typing so rapid
  // keystrokes don't spam the API.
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
    if (pos == null || _results.isEmpty) return;
    final routes = await RouteService.walkingMatrix(pos, _results);
    if (!mounted) return;
    // Fill every current result so each card resolves exactly once:
    // real Mapbox value if available, else a straight-line fallback.
    final filled = <String, ({int meters, int minutes})>{};
    for (final loc in _results) {
      filled[loc.id] = routes[loc.id] ??
          LocationService.compute(
              pos.lat, pos.lon, loc.latitude, loc.longitude);
    }
    setState(() => _routeCache = {..._routeCache, ...filled});
  }

  void _search(String query) {
    final q = query.toLowerCase().trim();

    // Relevance rank (lower = better): name match beats keyword/building match
    // beats category/description/alias-only match.
    int rel(CampusLocation l) {
      if (q.isEmpty) return 0;
      final name = l.name.toLowerCase();
      if (name == q) return 0;
      if (name.startsWith(q)) return 1;
      if (name.contains(q)) return 2;
      if (l.keywords.any((k) => k.toLowerCase().contains(q))) return 3;
      if (l.building.toLowerCase().contains(q)) return 4;
      if (l.description.toLowerCase().contains(q) ||
          l.category.label.toLowerCase().contains(q)) {
        return 5;
      }
      return 6; // fuzzy-only match (typo fallback)
    }

    setState(() {
      _results = searchLocations(query,
          category: _selectedCategory, extra: _firestorePois);
      // Sort by relevance first, then by distance (when GPS is available).
      _results.sort((a, b) {
        final r = rel(a).compareTo(rel(b));
        if (r != 0) return r;
        if (_userPos != null) {
          final da = LocationService.compute(
              _userPos!.lat, _userPos!.lon, a.latitude, a.longitude).meters;
          final db = LocationService.compute(
              _userPos!.lat, _userPos!.lon, b.latitude, b.longitude).meters;
          return da.compareTo(db);
        }
        return 0;
      });
    });

    // Fetch real Mapbox walking distances for the new result set.
    _fetchRoutes();

    // Debounce online place search — only fires 600 ms after user stops typing.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      if (_selectedCategory != null || query.trim().length < 2) {
        if (mounted) setState(() => _mapboxResults = []);
        return;
      }
      final places = await PlaceSearchService.search(query);
      if (mounted) setState(() => _mapboxResults = places);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // App bar area
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.arrow_back,
                          color: AppTheme.textPrimary, size: 20),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Campus Guide',
                    style: TextStyle(
                      color: AppTheme.primaryNavy,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: TextField(
                controller: _searchController,
                autofocus: widget.initialQuery.isEmpty,
                onChanged: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search,
                      color: AppTheme.textSecondary, size: 20),
                  hintText: 'Search buildings, faculties, or spots...',
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear,
                              color: AppTheme.textSecondary, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _search('');
                          },
                        )
                      : null,
                ),
              ),
            ),
            // Category filter chips
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: _categories
                    .map((c) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _CategoryChip(
                            label: c.$2,
                            selected: _selectedCategory == c.$1,
                            onTap: () {
                              setState(() => _selectedCategory = c.$1);
                              _search(_searchController.text);
                            },
                          ),
                        ))
                    .toList(),
              ),
            ),
            // Results list (local + Mapbox combined)
            Expanded(
              child: (_results.isEmpty && _mapboxResults.isEmpty)
                  ? _EmptyState(query: _searchController.text)
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        // ── Local / Firestore results ──────────────────────
                        if (_results.isNotEmpty) ...[
                          _SectionHeader(
                              label: 'Campus Locations',
                              count: _results.length),
                          const SizedBox(height: 8),
                          ..._results.asMap().entries.map((e) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _ResultCard(
                                  location: e.value,
                                  index: e.key,
                                  userPos: _userPos,
                                  routeOverride: _routeCache[e.value.id],
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => BuildingDetailScreen(
                                          location: e.value),
                                    ),
                                  ),
                                ),
                              )),
                        ],

                        // ── Mapbox results ─────────────────────────────────
                        if (_mapboxResults.isNotEmpty) ...[
                          if (_results.isNotEmpty)
                            const SizedBox(height: 8),
                          _SectionHeader(
                              label: 'More Places in Malaysia',
                              count: _mapboxResults.length,
                              subtitle: 'via OpenStreetMap'),
                          const SizedBox(height: 8),
                          ..._mapboxResults.asMap().entries.map((e) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _OnlineResultCard(
                                  place: e.value,
                                  index: e.key,
                                  onTap: () => _navigateToPlace(e.value),
                                ),
                              )),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // Converts an online search result to a temporary CampusLocation and
  // launches outdoor navigation directly (no bottom sheet needed).
  void _navigateToPlace(PlaceResult place) {
    final loc = CampusLocation(
      id: 'osm_${place.id}',
      name: place.name,
      description: place.address,
      category: LocationCategory.buildings,
      building: place.address,
      floorLabel: 'Outdoor',
      floor: 0,
      distanceMeters: 0,
      walkMinutes: 0,
      isIndoor: false,
      isAccessible: true,
      latitude: place.latitude,
      longitude: place.longitude,
    );
    Navigator.pushNamed(context, '/navigate', arguments: loc);
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryNavy : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            color: selected ? Colors.white : AppTheme.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final CampusLocation location;
  final int index;
  final UserPosition? userPos;
  final VoidCallback onTap;
  // Real Mapbox walking route for this location, if already fetched.
  final ({int meters, int minutes})? routeOverride;

  const _ResultCard({
    required this.location,
    required this.index,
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
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppTheme.chipBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(_icon, color: AppTheme.primaryBlue, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          location.name,
                          style: const TextStyle(
                            color: AppTheme.primaryNavy,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (location.isIndoor)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.warning.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'INDOOR',
                            style: TextStyle(
                              color: AppTheme.warning,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    location.description,
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          location.floorLabel.toUpperCase(),
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Builder(builder: (_) {
              // Show real Mapbox route once loaded; '…' while loading;
              // '—' when GPS is unavailable.
              final d = routeOverride;
              final distStr = d != null
                  ? LocationService.formatDistance(d.meters)
                  : (userPos == null ? '—' : '…');
              final minStr = d != null
                  ? '${d.minutes} MIN'
                  : (userPos == null ? '' : '…');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    distStr,
                    style: const TextStyle(
                      color: AppTheme.primaryNavy,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    minStr,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Text(
                    'WALK',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  FavoriteButton(location: location),
                ],
              );
            }),
          ],
        ),
      ).animate().fadeIn(delay: (index * 80).ms, duration: 400.ms).slideY(begin: 0.1),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String query;
  const _EmptyState({required this.query});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 64, color: AppTheme.textSecondary.withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          Text(
            query.isEmpty ? 'Start typing to search' : 'No results for "$query"',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

// ── Reusable favorite (bookmark) toggle ───────────────────────────────────────
// Live-reflects saved state via the favoritedIds stream. Hidden for guests.
class FavoriteButton extends StatelessWidget {
  final CampusLocation location;
  final double size;
  final Color? color;
  const FavoriteButton({
    super.key,
    required this.location,
    this.size = 22,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (AuthService.isGuest) return const SizedBox.shrink();
    return StreamBuilder<List<String>>(
      stream: FavoritesService.favoritedIds,
      initialData: FavoritesService.currentIds,
      builder: (context, snapshot) {
        final saved = (snapshot.data ?? []).contains(location.id);
        return IconButton(
          tooltip: saved ? 'Remove from favorites' : 'Save to favorites',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            saved ? Icons.bookmark : Icons.bookmark_outline,
            color: saved ? AppTheme.primaryBlue : (color ?? AppTheme.textSecondary),
            size: size,
          ),
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final nowSaved = await FavoritesService.toggle(location);
            messenger.showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 1),
                content: Text(nowSaved
                    ? 'Saved to favorites'
                    : 'Removed from favorites'),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  final int count;
  final String? subtitle;
  const _SectionHeader(
      {required this.label, required this.count, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label,
            style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppTheme.chipBackground,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('$count',
              style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
        ),
        if (subtitle != null) ...[
          const SizedBox(width: 6),
          Text(subtitle!,
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 11)),
        ],
      ],
    );
  }
}

// ── Online (OpenStreetMap) result card ────────────────────────────────────────

class _OnlineResultCard extends StatelessWidget {
  final PlaceResult place;
  final int index;
  final VoidCallback onTap;

  const _OnlineResultCard(
      {required this.place, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primaryBlue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.map_outlined,
                  color: AppTheme.primaryBlue, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(place.name,
                      style: const TextStyle(
                          color: AppTheme.primaryNavy,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  if (place.address.isNotEmpty)
                    Text(place.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.primaryNavy,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.navigation_outlined,
                      color: Colors.white, size: 14),
                  SizedBox(width: 4),
                  Text('Go',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      ).animate().fadeIn(delay: (index * 60).ms, duration: 300.ms),
    );
  }
}
