import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../app_theme.dart';
import '../models/location.dart';
import '../models/timetable_entry.dart';
import '../services/auth_service.dart';
import '../services/favorites_service.dart';
import '../services/location_service.dart';
import '../services/poi_service.dart';
import '../services/route_service.dart';
import '../services/timetable_service.dart';
import 'import_timetable_screen.dart';
import 'timetable_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  UserPosition? _userPos;

  // Real Mapbox walking distance per bookmarked location id.
  Map<String, ({int meters, int minutes})> _routeCache = {};

  @override
  void initState() {
    super.initState();
    _loadUserPosition();
  }

  Future<void> _loadUserPosition() async {
    // Instant start with the last cached position, then refine.
    final last = await LocationService.getLastKnown();
    if (last != null && mounted) setState(() => _userPos = last);
    final pos = await LocationService.getPosition();
    if (mounted) setState(() => _userPos = pos ?? last);
  }

  // Fetches real Mapbox walking distance for any uncached bookmarks in a single
  // Matrix call (API-safe — never re-fetches an id already cached).
  Future<void> _fetchRoutes(List<CampusLocation> dests) async {
    final pos = _userPos;
    final missing =
        dests.where((l) => !_routeCache.containsKey(l.id)).toList();
    if (pos == null || missing.isEmpty) return;
    final routes = await RouteService.walkingMatrix(pos, missing);
    if (!mounted) return;
    final filled = <String, ({int meters, int minutes})>{};
    for (final loc in missing) {
      filled[loc.id] = routes[loc.id] ??
          LocationService.compute(
              pos.lat, pos.lon, loc.latitude, loc.longitude);
    }
    setState(() => _routeCache = {..._routeCache, ...filled});
  }

  @override
  Widget build(BuildContext context) {
    final isStaff = AuthService.isStaff;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Saved Places',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.search,
                              color: AppTheme.textPrimary),
                          onPressed: () {},
                        ),
                      ],
                    ).animate().fadeIn(duration: 400.ms),
                    const SizedBox(height: 12),

                    // Guest notice
                    if (AuthService.isGuest)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.warning.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppTheme.warning.withValues(alpha: 0.3)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline,
                                color: AppTheme.warning, size: 16),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sign in to save favourites across devices.',
                                style: TextStyle(
                                    color: AppTheme.warning, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),

                    if (!isStaff) ...[
                      // Today's classes — live from the user's timetable.
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Today's Classes  ·  ${weekdayLong(DateTime.now().weekday)}",
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const TimetableScreen()),
                            ),
                            style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 0),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap),
                            child: const Text('View week',
                                style: TextStyle(
                                    color: AppTheme.primaryBlue,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const _TodayClasses()
                          .animate()
                          .fadeIn(delay: 150.ms, duration: 500.ms),
                      const SizedBox(height: 24),
                    ],

                    // Bookmarked POIs — live from Firestore
                    const Text(
                      'Bookmarked POIs',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),

                    StreamBuilder<List<CampusLocation>>(
                      stream: FavoritesService.favorites,
                      initialData: FavoritesService.currentFavorites,
                      builder: (context, snapshot) {
                        // hasLoaded, not connectionState — the stream is a
                        // shared broadcast, so a late listener is already
                        // "active" even before the first snapshot arrives.
                        if (!FavoritesService.hasLoaded) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                                child: CircularProgressIndicator(
                                    color: AppTheme.primaryNavy)),
                          );
                        }

                        final bookmarked = snapshot.data ?? [];

                        if (bookmarked.isEmpty) {
                          return _EmptyFavourites(
                            isGuest: AuthService.isGuest,
                          );
                        }

                        // Self-healing: fetch real Mapbox distance for any
                        // bookmark still missing from the cache.
                        if (_userPos != null &&
                            bookmarked.any(
                                (l) => !_routeCache.containsKey(l.id))) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _fetchRoutes(bookmarked);
                          });
                        }

                        return Column(
                          children: bookmarked.asMap().entries.map((e) {
                            return _BookmarkCard(
                              location: e.value,
                              index: e.key,
                              userPos: _userPos,
                              routeOverride: _routeCache[e.value.id],
                              onRemove: () =>
                                  FavoritesService.remove(e.value.id),
                              onNavigate: () => Navigator.pushNamed(
                                context,
                                '/navigate',
                                arguments: e.value,
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),

                    if (!isStaff) ...[
                      const SizedBox(height: 24),
                      // Quick Actions
                      const Text(
                        'Quick Actions',
                        style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ImportTimetableButton(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ImportTimetableScreen()),
                        ),
                      ).animate().fadeIn(delay: 300.ms, duration: 400.ms),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyFavourites extends StatelessWidget {
  final bool isGuest;
  const _EmptyFavourites({required this.isGuest});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(Icons.bookmark_border,
              size: 48,
              color: AppTheme.textSecondary.withValues(alpha: 0.3)),
          const SizedBox(height: 12),
          Text(
            isGuest
                ? 'Sign in to save places'
                : 'No saved places yet',
            style: TextStyle(
              color: AppTheme.textSecondary.withValues(alpha: 0.6),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's classes, straight from the user's saved timetable.
///
/// Replaces a hardcoded card that always claimed the same lecture was on
/// TODAY. The highlight now means something: NOW while a class is running,
/// NEXT for the following one, nothing once the day is over.
class _TodayClasses extends StatelessWidget {
  const _TodayClasses();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    return StreamBuilder<List<CampusLocation>>(
      stream: PoiService.stream,
      builder: (context, poiSnap) {
        final extra = poiSnap.data ?? const <CampusLocation>[];

        return StreamBuilder<List<TimetableEntry>>(
          stream: TimetableService.entries,
          initialData: TimetableService.currentEntries,
          builder: (context, snapshot) {
            // hasLoaded, not connectionState — same shared-broadcast reason as
            // the bookmarks list below.
            if (!TimetableService.hasLoaded) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                    child:
                        CircularProgressIndicator(color: AppTheme.primaryNavy)),
              );
            }

            final all = snapshot.data ?? const <TimetableEntry>[];
            final today = all.where((e) => e.occursOn(now)).toList()
              ..sort((a, b) => a.startMin.compareTo(b.startMin));

            if (today.isEmpty) {
              return _EmptyToday(hasTimetable: all.isNotEmpty);
            }

            // The class running now, else the next one still to start.
            final nowIndex = today.indexWhere((e) => e.coversTime(now));
            final minutes = now.hour * 60 + now.minute;
            final nextIndex =
                nowIndex >= 0 ? -1 : today.indexWhere((e) => e.startMin > minutes);

            return Column(
              children: today.asMap().entries.map((entry) {
                final i = entry.key;
                final e = entry.value;
                final isNow = i == nowIndex;
                final isNext = i == nextIndex;
                return ClassCard(
                  entry: e,
                  extra: extra,
                  highlight: isNow || isNext,
                  badge: isNow ? 'NOW' : (isNext ? 'NEXT' : null),
                  // Without this the card's "Set room to enable navigation"
                  // button renders disabled — a class imported without a
                  // resolved room would look unfixable from here.
                  onSetRoom: () => setClassRoom(context, e),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TimetableScreen()),
                  ),
                );
              }).toList(),
            );
          },
        );
      },
    );
  }
}

class _EmptyToday extends StatelessWidget {
  final bool hasTimetable;
  const _EmptyToday({required this.hasTimetable});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: AppTheme.chipBackground.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
      ),
      child: Column(
        children: [
          Icon(
            hasTimetable
                ? Icons.free_breakfast_outlined
                : Icons.calendar_month_outlined,
            size: 34,
            color: AppTheme.textSecondary.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 10),
          Text(
            hasTimetable ? 'No classes today' : 'No timetable yet',
            style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            hasTimetable
                ? 'Tap "View week" to see the rest of your week.'
                : 'Import your timetable for one-tap directions to every class.',
            textAlign: TextAlign.center,
            style:
                const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

class _BookmarkCard extends StatelessWidget {
  final CampusLocation location;
  final int index;
  final UserPosition? userPos;
  final VoidCallback onRemove;
  final VoidCallback onNavigate;
  // Real Mapbox walking route for this location, if already fetched.
  final ({int meters, int minutes})? routeOverride;

  const _BookmarkCard({
    required this.location,
    required this.index,
    required this.onRemove,
    required this.onNavigate,
    this.userPos,
    this.routeOverride,
  });

  String _distanceLabel() {
    // Real Mapbox distance once loaded; '…' while loading; '—' without GPS.
    if (routeOverride != null) {
      return '${LocationService.formatDistance(routeOverride!.meters)} away';
    }
    return userPos == null ? '—' : '…';
  }

  IconData get _icon {
    switch (location.category) {
      case LocationCategory.facilities:
        return Icons.local_library_outlined;
      case LocationCategory.cafeterias:
        return Icons.restaurant_outlined;
      case LocationCategory.buildings:
        return Icons.apartment_outlined;
      case LocationCategory.parking:
        return Icons.local_parking_outlined;
      case LocationCategory.fsktm:
        return Icons.computer_outlined;
      case LocationCategory.accommodation:
        return Icons.hotel_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  '${_distanceLabel()}  •  ${location.building}',
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onNavigate,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.chipBackground,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.navigation_outlined,
                  color: AppTheme.primaryNavy, size: 18),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bookmark_remove_outlined,
                  color: AppTheme.danger, size: 18),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: (200 + index * 80).ms, duration: 400.ms);
  }
}

class _ImportTimetableButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ImportTimetableButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: AppTheme.primaryNavy,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.upload_file, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text(
              'Import Class Timetable',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(width: 10),
            Icon(Icons.arrow_forward, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }
}
