import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import '../data/campus_data.dart';
import '../models/location.dart';
import '../services/poi_service.dart';
import 'add_location_screen.dart';

class ManageLocationsScreen extends StatefulWidget {
  const ManageLocationsScreen({super.key});

  @override
  State<ManageLocationsScreen> createState() => _ManageLocationsScreenState();
}

class _ManageLocationsScreenState extends State<ManageLocationsScreen> {
  String _query = '';
  bool _missingPhotosOnly = false;

  bool _hasNoPhoto(CampusLocation location) =>
      location.imageUrl?.trim().isEmpty ?? true;

  IconData _iconFor(LocationCategory c) {
    switch (c) {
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

  bool _matches(CampusLocation l) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return l.name.toLowerCase().contains(q) ||
        l.building.toLowerCase().contains(q) ||
        l.category.label.toLowerCase().contains(q);
  }

  Future<void> _openAdd() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddLocationScreen()),
    );
  }

  Future<void> _openEdit(CampusLocation loc) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddLocationScreen(editLocation: loc)),
    );
  }

  Future<void> _confirmDelete(
    CampusLocation loc,
    bool isBuiltInOverride,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete location?'),
        content: Text(
          isBuiltInOverride
              ? 'This will reset "${loc.name}" back to its built-in default.'
              : 'Permanently remove "${loc.name}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await PoiService.delete(loc.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${loc.name} ${isBuiltInOverride ? 'reset' : 'deleted'}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _importBuiltIns() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final (count, renamed) = await PoiService.syncBuiltIns(allLocations);
      if (!mounted) return;
      final parts = [
        if (count > 0) '$count imported',
        if (renamed > 0) '$renamed renamed',
      ];
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            parts.isEmpty
                ? 'All built-in locations are already up to date.'
                : 'Built-in locations synced — ${parts.join(', ')}.',
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      // Almost always a Firestore rules rejection — show it rather than
      // failing silently, which is what hid this for so long.
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 6),
          content: Text('Sync failed: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        title: const Text(
          'Manage Locations',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'import') _importBuiltIns();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(
                      Icons.download_outlined,
                      size: 18,
                      color: AppTheme.primaryNavy,
                    ),
                    SizedBox(width: 10),
                    Text('Import built-ins to editable'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: AppTheme.primaryNavy,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Add',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
      body: StreamBuilder<List<CampusLocation>>(
        stream: PoiService.stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Unable to load locations. Check your connection and reopen this page.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final firestore = snapshot.data ?? [];
          final firestoreIds = firestore.map((l) => l.id).toSet();
          final builtInIds = allLocations.map((l) => l.id).toSet();

          // Custom = Firestore docs. Built-in = hardcoded not overridden.
          final missing =
              <CampusLocation>[
                  ...firestore,
                  ...allLocations.where((l) => !firestoreIds.contains(l.id)),
                ].where(_hasNoPhoto).where(_matches).toList()
                ..sort((a, b) => a.name.compareTo(b.name));
          final custom =
              firestore
                  .where(_matches)
                  .where((l) => !_missingPhotosOnly || _hasNoPhoto(l))
                  .toList()
                ..sort((a, b) => a.name.compareTo(b.name));
          final builtIn =
              allLocations
                  .where((l) => !firestoreIds.contains(l.id))
                  .where(_matches)
                  .where((l) => !_missingPhotosOnly || _hasNoPhoto(l))
                  .toList()
                ..sort((a, b) => a.name.compareTo(b.name));

          return CustomScrollView(
            slivers: [
              // Search field
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Filter locations…',
                      prefixIcon: const Icon(
                        Icons.search,
                        color: AppTheme.textSecondary,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: !_missingPhotosOnly,
                        onSelected: (_) =>
                            setState(() => _missingPhotosOnly = false),
                      ),
                      ChoiceChip(
                        label: Text('No photo (${missing.length})'),
                        selected: _missingPhotosOnly,
                        onSelected: (_) =>
                            setState(() => _missingPhotosOnly = true),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.copy_outlined, size: 18),
                        label: const Text('Copy missing list'),
                        onPressed: missing.isEmpty
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(context);
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: missing
                                        .map(
                                          (l) =>
                                              '${l.name} | ${l.category.label} | ${l.id}',
                                        )
                                        .join('\n'),
                                  ),
                                );
                                if (!mounted) return;
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Copied ${missing.length} locations without photos.',
                                    ),
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text(
                    'No photo = no image link saved. Counts and copied list follow your search; broken links are not checked.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ),

              // Custom / editable section
              if (custom.isNotEmpty) _header('My Locations (${custom.length})'),
              ...custom.map(
                (loc) => SliverToBoxAdapter(
                  child: _LocationTile(
                    location: loc,
                    icon: _iconFor(loc.category),
                    badge: builtInIds.contains(loc.id)
                        ? 'Customized'
                        : 'Custom',
                    badgeColor: AppTheme.primaryBlue,
                    onEdit: () => _openEdit(loc),
                    onDelete: () =>
                        _confirmDelete(loc, builtInIds.contains(loc.id)),
                  ),
                ),
              ),

              // Built-in section
              if (builtIn.isNotEmpty)
                _header('Built-in Defaults (${builtIn.length})'),
              ...builtIn.map(
                (loc) => SliverToBoxAdapter(
                  child: _LocationTile(
                    location: loc,
                    icon: _iconFor(loc.category),
                    badge: 'Built-in',
                    badgeColor: AppTheme.textSecondary,
                    onEdit: () => _openEdit(loc),
                    onDelete: null, // built-ins can't be deleted directly
                  ),
                ),
              ),

              // Empty state
              if (custom.isEmpty && builtIn.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: 80),
                    child: Center(
                      child: Text(
                        'No locations match your filter.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 90)),
            ],
          );
        },
      ),
    );
  }

  SliverToBoxAdapter _header(String text) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppTheme.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
    ),
  );
}

class _LocationTile extends StatelessWidget {
  final CampusLocation location;
  final IconData icon;
  final String badge;
  final Color badgeColor;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _LocationTile({
    required this.location,
    required this.icon,
    required this.badge,
    required this.badgeColor,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
            child: Icon(icon, color: AppTheme.primaryBlue, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        location.name,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${location.building}  •  ${location.floorLabel}',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
                  style: TextStyle(
                    color: AppTheme.textSecondary.withValues(alpha: 0.7),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          // Edit
          IconButton(
            onPressed: onEdit,
            icon: const Icon(
              Icons.edit_outlined,
              color: AppTheme.primaryNavy,
              size: 20,
            ),
            tooltip: 'Edit',
          ),
          // Delete (only for Firestore docs)
          if (onDelete != null)
            IconButton(
              onPressed: onDelete,
              icon: const Icon(
                Icons.delete_outline,
                color: AppTheme.danger,
                size: 20,
              ),
              tooltip: 'Delete',
            ),
        ],
      ),
    );
  }
}
