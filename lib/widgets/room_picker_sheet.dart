import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/campus_data.dart';
import '../models/location.dart';
import '../services/poi_service.dart';

/// Bottom sheet for choosing the room a class is held in.
///
/// Returns the picked [CampusLocation], or null if dismissed. Shared by the
/// manual class editor and the import preview — the import preview needs it
/// because a room string that only matched weakly must be confirmed by the
/// user rather than silently guessed.
Future<CampusLocation?> showRoomPicker(
  BuildContext context, {
  String? initialQuery,
  List<String> suggestedIds = const [],
}) {
  return showModalBottomSheet<CampusLocation>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RoomPickerSheet(
      initialQuery: initialQuery,
      suggestedIds: suggestedIds,
    ),
  );
}

class _RoomPickerSheet extends StatefulWidget {
  final String? initialQuery;
  final List<String> suggestedIds;

  const _RoomPickerSheet({this.initialQuery, required this.suggestedIds});

  @override
  State<_RoomPickerSheet> createState() => _RoomPickerSheetState();
}

class _RoomPickerSheetState extends State<_RoomPickerSheet> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialQuery ?? '');
  String _query = '';

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery ?? '';
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: StreamBuilder<List<CampusLocation>>(
            stream: PoiService.stream,
            builder: (context, snapshot) {
              final extra = snapshot.data ?? const <CampusLocation>[];

              // searchLocations('') returns everything, which is the right
              // "browse" behaviour when the sheet opens with no query.
              var results = searchLocations(_query, extra: extra);

              // Float the matcher's own candidates to the top so the user
              // doesn't have to hunt for the room we nearly picked.
              if (widget.suggestedIds.isNotEmpty) {
                final rank = {
                  for (var i = 0; i < widget.suggestedIds.length; i++)
                    widget.suggestedIds[i]: i
                };
                results = [...results]..sort((a, b) {
                    final ra = rank[a.id] ?? 999;
                    final rb = rank[b.id] ?? 999;
                    return ra.compareTo(rb);
                  });
              }

              return Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Choose room',
                            style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      controller: _ctrl,
                      autofocus: widget.initialQuery == null,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search rooms and buildings…',
                        prefixIcon:
                            Icon(Icons.search, color: AppTheme.textSecondary),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: results.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Text(
                                'No place matches that.\nTry a shorter search, '
                                'e.g. "micro lab" or "DK".',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: AppTheme.textSecondary, fontSize: 13),
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                            itemCount: results.length,
                            itemBuilder: (context, i) {
                              final loc = results[i];
                              final suggested =
                                  widget.suggestedIds.contains(loc.id);
                              return ListTile(
                                leading: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: suggested
                                        ? AppTheme.primaryBlue
                                            .withValues(alpha: 0.12)
                                        : AppTheme.chipBackground,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    loc.isIndoor
                                        ? Icons.meeting_room_outlined
                                        : Icons.place_outlined,
                                    size: 20,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                                title: Text(
                                  loc.name,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  '${loc.building}  •  ${loc.floorLabel}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary),
                                ),
                                trailing: suggested
                                    ? const Icon(Icons.auto_awesome,
                                        size: 16, color: AppTheme.primaryBlue)
                                    : null,
                                onTap: () => Navigator.pop(context, loc),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
