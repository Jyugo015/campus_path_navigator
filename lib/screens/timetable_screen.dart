import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../app_theme.dart';
import '../data/room_matcher.dart';
import '../models/location.dart';
import '../models/timetable_entry.dart';
import '../services/poi_service.dart';
import '../services/timetable_service.dart';
import '../widgets/room_picker_sheet.dart';
import 'edit_class_screen.dart';
import 'import_timetable_screen.dart';

/// Asks the user which campus location a class is in, and stores the answer.
///
/// Lives beside [ClassCard] rather than inside one screen's State because the
/// card is used in two places — the weekly timetable and Saved > Today's
/// Classes — and its "Set room to enable navigation" button is dead wherever
/// this isn't wired up.
///
/// The picked location's name REPLACES the imported room text, matching what
/// Edit Class does. A deliberate choice is not an auto-match: the card has to
/// show what was just chosen, or the change reads as having failed.
Future<void> setClassRoom(BuildContext context, TimetableEntry e) async {
  final loc = await showRoomPicker(
    context,
    initialQuery: e.roomRaw.isEmpty ? null : normalizeRoom(e.roomRaw),
    suggestedIds: e.roomLocationId == null ? const [] : [e.roomLocationId!],
  );
  if (loc == null) return;
  await TimetableService.update(e.copyWith(
    roomLocationId: loc.id,
    roomRaw: loc.name,
    needsReview: false,
  ));
}

/// Full weekly timetable: one tab per day, each a time-ordered list of classes
/// that can be navigated to, edited, or deleted.
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 7, vsync: this, initialIndex: _todayIndex);

  static int get _todayIndex => DateTime.now().weekday - 1;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _openAdd() => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EditClassScreen(initialWeekday: _tabs.index + 1),
        ),
      );

  Future<void> _openEdit(TimetableEntry e) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EditClassScreen(editEntry: e)),
      );

  Future<void> _openImport() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ImportTimetableScreen()),
      );

  Future<void> _confirmDelete(TimetableEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete class?'),
        content: Text(
            'Remove "${e.displayTitle}" on ${weekdayLong(e.weekday)} at '
            '${e.startLabel}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.danger, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await TimetableService.remove(e.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${e.displayTitle} deleted')));
  }

  Future<void> _confirmClearAll(int count) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Clear timetable?'),
        content: Text('This deletes all $count classes. '
            'You can import your timetable again afterwards.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.danger, foregroundColor: Colors.white),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await TimetableService.clearAll();
      messenger.showSnackBar(const SnackBar(content: Text('Timetable cleared')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text('Could not clear: $e'),
        backgroundColor: AppTheme.danger,
      ));
    }
  }

  Future<void> _setRoom(TimetableEntry e) => setClassRoom(context, e);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        title: const Text('My Timetable',
            style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          StreamBuilder<List<TimetableEntry>>(
            stream: TimetableService.entries,
            initialData: TimetableService.currentEntries,
            builder: (context, snapshot) {
              final count = (snapshot.data ?? const []).length;
              return PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'import') _openImport();
                  if (v == 'clear') _confirmClearAll(count);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'import',
                    child: Row(children: [
                      Icon(Icons.upload_file,
                          size: 18, color: AppTheme.primaryNavy),
                      SizedBox(width: 10),
                      Text('Import timetable file'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'clear',
                    enabled: count > 0,
                    child: const Row(children: [
                      Icon(Icons.delete_sweep_outlined,
                          size: 18, color: AppTheme.danger),
                      SizedBox(width: 10),
                      Text('Clear all'),
                    ]),
                  ),
                ],
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: [
            for (var d = 1; d <= 7; d++)
              Tab(text: d == DateTime.now().weekday
                  ? '${weekdayShort(d)} •'
                  : weekdayShort(d)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: AppTheme.primaryNavy,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add class',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      body: StreamBuilder<List<CampusLocation>>(
        stream: PoiService.stream,
        builder: (context, poiSnap) {
          final extra = poiSnap.data ?? const <CampusLocation>[];
          return StreamBuilder<List<TimetableEntry>>(
            stream: TimetableService.entries,
            initialData: TimetableService.currentEntries,
            builder: (context, snapshot) {
              // hasLoaded, not connectionState — the stream is a shared
              // broadcast, so a late listener is already "active" before the
              // first snapshot arrives.
              if (!TimetableService.hasLoaded) {
                return const Center(
                    child:
                        CircularProgressIndicator(color: AppTheme.primaryNavy));
              }
              final all = snapshot.data ?? const <TimetableEntry>[];

              return TabBarView(
                controller: _tabs,
                children: [
                  for (var d = 1; d <= 7; d++)
                    _DayList(
                      entries: all.where((e) => e.weekday == d).toList(),
                      extra: extra,
                      isEmptyTimetable: all.isEmpty,
                      onEdit: _openEdit,
                      onDelete: _confirmDelete,
                      onSetRoom: _setRoom,
                      onImport: _openImport,
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _DayList extends StatelessWidget {
  final List<TimetableEntry> entries;
  final List<CampusLocation> extra;
  final bool isEmptyTimetable;
  final void Function(TimetableEntry) onEdit;
  final void Function(TimetableEntry) onDelete;
  final void Function(TimetableEntry) onSetRoom;
  final VoidCallback onImport;

  const _DayList({
    required this.entries,
    required this.extra,
    required this.isEmptyTimetable,
    required this.onEdit,
    required this.onDelete,
    required this.onSetRoom,
    required this.onImport,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isEmptyTimetable
                    ? Icons.calendar_month_outlined
                    : Icons.free_breakfast_outlined,
                size: 44,
                color: AppTheme.textSecondary.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 12),
              Text(
                isEmptyTimetable ? 'No timetable yet' : 'No classes this day',
                style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                isEmptyTimetable
                    ? 'Upload the iCal file TimeEdit exports, or add classes '
                        'one at a time.'
                    : 'Enjoy the gap.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13),
              ),
              if (isEmptyTimetable) ...[
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('Import timetable'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        return ClassCard(
          entry: e,
          extra: extra,
          onTap: () => onEdit(e),
          onDelete: () => onDelete(e),
          onSetRoom: () => onSetRoom(e),
        ).animate().fadeIn(delay: (100 + i * 60).ms, duration: 350.ms);
      },
    );
  }
}

/// One class. Shared by the weekly view and the Saved page's today summary.
class ClassCard extends StatelessWidget {
  final TimetableEntry entry;
  final List<CampusLocation> extra;

  /// Highlights the card — used for the class happening now / next up.
  final bool highlight;

  /// Text of the highlight badge, e.g. 'NOW' or 'NEXT'.
  final String? badge;

  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onSetRoom;

  const ClassCard({
    super.key,
    required this.entry,
    required this.extra,
    this.highlight = false,
    this.badge,
    this.onTap,
    this.onDelete,
    this.onSetRoom,
  });

  @override
  Widget build(BuildContext context) {
    final location = locationForId(entry.roomLocationId, extra: extra);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: highlight ? AppTheme.primaryNavy : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: highlight
                ? AppTheme.primaryNavy
                : const Color(0xFFEEF2FF),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.displayTitle,
                        style: TextStyle(
                          color: highlight ? Colors.white : AppTheme.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (entry.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          entry.subtitle,
                          style: TextStyle(
                            color: highlight
                                ? Colors.white70
                                : AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: highlight
                          ? Colors.white.withValues(alpha: 0.18)
                          : AppTheme.primaryBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        color: highlight ? Colors.white : AppTheme.primaryBlue,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                if (onDelete != null)
                  GestureDetector(
                    onTap: onDelete,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(Icons.delete_outline,
                          size: 20,
                          color: highlight
                              ? Colors.white70
                              : AppTheme.textSecondary),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.schedule,
                    size: 15,
                    color: highlight ? Colors.white70 : AppTheme.textSecondary),
                const SizedBox(width: 6),
                Text(
                  entry.timeLabel,
                  style: TextStyle(
                    color: highlight ? Colors.white : AppTheme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 14),
                Icon(
                    entry.isOnline
                        ? Icons.videocam_outlined
                        : Icons.place_outlined,
                    size: 15,
                    color: highlight ? Colors.white70 : AppTheme.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    entry.isOnline
                        ? (entry.roomRaw.isEmpty
                            ? 'Online'
                            : 'Online  ·  ${entry.roomRaw}')
                        : (entry.roomRaw.isEmpty
                            ? 'No room set'
                            : entry.roomRaw),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: highlight
                          ? Colors.white70
                          : AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            // An online class has nowhere to walk to, so it gets neither the
            // Navigate button nor the "set a room" nag — that prompt has no
            // right answer and would never go away. No trailing gap either,
            // or the card would sit taller than its content.
            if (!entry.isOnline) const SizedBox(height: 12),
            if (entry.isOnline)
              const SizedBox.shrink()
            else if (location != null)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pushNamed(context, '/navigate',
                      arguments: location),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        highlight ? Colors.white : AppTheme.primaryNavy,
                    foregroundColor:
                        highlight ? AppTheme.primaryNavy : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.navigation_outlined, size: 18),
                  label: const Text('Navigate now'),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onSetRoom,
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        highlight ? Colors.white : AppTheme.warning,
                    side: BorderSide(
                        color: highlight
                            ? Colors.white54
                            : AppTheme.warning.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                  label: const Text('Set room to enable navigation'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
