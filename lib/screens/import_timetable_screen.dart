import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/room_matcher.dart';
import '../models/location.dart';
import '../models/timetable_entry.dart';
import '../services/poi_service.dart';
import '../services/timetable_import.dart';
import '../services/timetable_service.dart';
import '../widgets/room_picker_sheet.dart';

/// Upload-and-parse timetable import.
///
/// The file comes from TimeEdit's Export menu — iCal for preference, though a
/// Text export is accepted too and the format is decided by reading the bytes,
/// not by trusting the extension.
///
/// A room the matcher wasn't confident about is NEVER auto-assigned — it shows
/// an amber chip the user taps to pick the room, because a silently wrong room
/// sends them to the wrong building.
class ImportTimetableScreen extends StatefulWidget {
  const ImportTimetableScreen({super.key});

  @override
  State<ImportTimetableScreen> createState() => _ImportTimetableScreenState();
}

class _ImportTimetableScreenState extends State<ImportTimetableScreen> {
  TimetableParseResult? _result;

  /// Name of the uploaded file, shown so the user can tell they picked the
  /// right one. Null means nothing has been loaded yet.
  String? _fileName;
  bool _picking = false;

  /// Resolved room per entry id — starts from the matcher, overridden by the
  /// user through the picker.
  final Map<String, String?> _roomIds = {};
  final Map<String, RoomMatch> _matches = {};

  bool _showIssues = false;
  bool _importing = false;

  Future<void> _pickFile() async {
    setState(() => _picking = true);
    try {
      // FileType.any on purpose. Filtering by extension or MIME hides the
      // user's own file from them: Android content providers report .ics as
      // text/calendar, application/octet-stream, or nothing at all. Accept
      // anything and let the parser decide.
      final picked = await FilePicker.pickFiles(withData: true);
      if (!mounted) return;
      if (picked == null || picked.files.isEmpty) {
        setState(() => _picking = false); // cancelled
        return;
      }

      final file = picked.files.first;
      final issues = <ParseIssue>[];
      final bytes = file.bytes;
      final text = bytes == null
          ? null
          : decodeTimetableBytes(bytes, issues);

      if (text == null) {
        setState(() {
          _picking = false;
          _fileName = file.name;
          _clearParse();
          _result = TimetableParseResult(
            entries: const [],
            issues: issues.isNotEmpty
                ? issues
                : [
                    const ParseIssue(ParseSeverity.fatal,
                        "Couldn't read that file. Try downloading it again.")
                  ],
          );
        });
        return;
      }

      _fileName = file.name;
      _parse(text);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _clearParse();
        _result = TimetableParseResult(entries: const [], issues: [
          ParseIssue(ParseSeverity.fatal, "Couldn't open that file ($e)."),
        ]);
      });
    } finally {
      if (mounted && _picking) setState(() => _picking = false);
    }
  }

  void _clearParse() {
    _result = null;
    _roomIds.clear();
    _matches.clear();
    _showIssues = false;
  }

  void _clearFile() {
    setState(() {
      _fileName = null;
      _clearParse();
    });
  }

  void _parse(String value) {
    final result = parseTimetableAuto(value);
    _roomIds.clear();
    _matches.clear();
    for (final e in result.entries) {
      final m = matchRoom(e.roomRaw);
      _matches[e.id] = m;
      _roomIds[e.id] = m.locationId; // null unless exact/strong
    }
    setState(() {
      _result = result;
      _picking = false;
    });
  }

  Future<void> _pickRoomFor(TimetableEntry e) async {
    final m = _matches[e.id];
    final loc = await showRoomPicker(
      context,
      initialQuery: m?.normalized.isNotEmpty == true ? m!.normalized : null,
      suggestedIds: m?.candidateLocationIds ?? const [],
    );
    if (loc == null) return;
    setState(() => _roomIds[e.id] = loc.id);
  }

  Future<void> _import() async {
    final entries = _result?.entries ?? const <TimetableEntry>[];
    if (entries.isEmpty) return;
    setState(() => _importing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final resolved = entries.map((e) {
        final id = _roomIds[e.id];
        return e.copyWith(
          roomLocationId: id,
          clearRoomLocationId: id == null,
          needsReview: e.needsReview || id == null,
        );
      }).toList();
      await TimetableService.addAll(resolved);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text('Imported ${resolved.length} '
            '${resolved.length == 1 ? "class" : "classes"}'),
        backgroundColor: AppTheme.success,
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _importing = false);
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('Import failed: $e'),
        backgroundColor: AppTheme.danger,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final entries = result?.entries ?? const <TimetableEntry>[];
    final unresolved =
        entries.where((e) => _roomIds[e.id] == null).length;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        title: const Text('Import Timetable',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      bottomNavigationBar: entries.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ElevatedButton(
                  onPressed: _importing ? null : _import,
                  child: _importing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Text('Import ${entries.length} '
                          '${entries.length == 1 ? "class" : "classes"}'),
                ),
              ),
            ),
      body: StreamBuilder<List<CampusLocation>>(
        stream: PoiService.stream,
        builder: (context, poiSnap) {
          final extra = poiSnap.data ?? const <CampusLocation>[];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              const _HowTo(),
              const SizedBox(height: 16),
              if (_fileName == null)
                _UploadButton(busy: _picking, onPressed: _pickFile)
              else
                _FileChip(
                  name: _fileName!,
                  count: entries.length,
                  failed: result != null && entries.isEmpty,
                  onClear: _clearFile,
                ),
              const SizedBox(height: 16),

              if (result != null) ...[
                if (entries.isEmpty)
                  _FatalBox(issues: result.issues)
                else ...[
                  _Summary(
                    total: entries.length,
                    unresolved: unresolved,
                    skipped: result.skippedBlocks,
                  ),
                  const SizedBox(height: 12),
                  ..._buildPreview(entries, extra),
                  if (result.warnings.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _IssuesPanel(
                      issues: result.warnings,
                      expanded: _showIssues,
                      onToggle: () =>
                          setState(() => _showIssues = !_showIssues),
                    ),
                  ],
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildPreview(
      List<TimetableEntry> entries, List<CampusLocation> extra) {
    final out = <Widget>[];
    int? lastDay;
    for (final e in entries) {
      if (e.weekday != lastDay) {
        lastDay = e.weekday;
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: Text(
            weekdayLong(e.weekday).toUpperCase(),
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
        ));
      }
      out.add(_PreviewRow(
        entry: e,
        resolved: locationForId(_roomIds[e.id], extra: extra),
        onPickRoom: () => _pickRoomFor(e),
      ));
    }
    return out;
  }
}

class _HowTo extends StatelessWidget {
  const _HowTo();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.chipBackground,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: AppTheme.primaryBlue),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Open your timetable in TimeEdit, choose Export and download the '
              'iCal file, then upload it here. Repeated dates for the same '
              'class are merged into one weekly slot automatically.',
              style: TextStyle(
                  color: AppTheme.textPrimary, fontSize: 12.5, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;

  const _UploadButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ElevatedButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.upload_file, size: 22),
        label: Text(busy ? 'Opening…' : 'Upload timetable file',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// The loaded file, with a way back to the picker.
class _FileChip extends StatelessWidget {
  final String name;
  final int count;
  final bool failed;
  final VoidCallback onClear;

  const _FileChip({
    required this.name,
    required this.count,
    required this.failed,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final tint = failed ? AppTheme.danger : AppTheme.success;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(failed ? Icons.error_outline : Icons.description_outlined,
              size: 20, color: tint),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  failed
                      ? "Couldn't read this file"
                      : '$count ${count == 1 ? "class" : "classes"} found',
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClear,
            icon: const Icon(Icons.close, size: 20),
            color: AppTheme.textSecondary,
            tooltip: 'Choose a different file',
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final int total;
  final int unresolved;
  final int skipped;

  const _Summary(
      {required this.total, required this.unresolved, required this.skipped});

  @override
  Widget build(BuildContext context) {
    final bad = unresolved > 0 || skipped > 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bad
            ? AppTheme.warning.withValues(alpha: 0.1)
            : AppTheme.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: (bad ? AppTheme.warning : AppTheme.success)
                .withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(bad ? Icons.warning_amber_rounded : Icons.check_circle_outline,
              size: 18, color: bad ? AppTheme.warning : AppTheme.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                'Found $total weekly ${total == 1 ? "class" : "classes"}',
                if (unresolved > 0) '$unresolved need a room',
                if (skipped > 0)
                  "$skipped ${skipped == 1 ? "block" : "blocks"} couldn't be read",
              ].join('  •  '),
              style: TextStyle(
                color: bad ? const Color(0xFF8A6D0B) : AppTheme.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final TimetableEntry entry;
  final CampusLocation? resolved;
  final VoidCallback onPickRoom;

  const _PreviewRow({
    required this.entry,
    required this.resolved,
    required this.onPickRoom,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.displayTitle,
                  style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                entry.timeLabel,
                style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (entry.activity.isNotEmpty) entry.activity,
              '${entry.occurrences} '
                  '${entry.occurrences == 1 ? "date" : "dates"}',
              if (entry.firstDate != null && entry.lastDate != null)
                '${entry.firstDate} → ${entry.lastDate}',
            ].join('  ·  '),
            style:
                const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: onPickRoom,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: resolved != null
                    ? AppTheme.success.withValues(alpha: 0.1)
                    : AppTheme.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    resolved != null
                        ? Icons.check_circle_outline
                        : Icons.edit_location_alt_outlined,
                    size: 16,
                    color: resolved != null
                        ? AppTheme.success
                        : const Color(0xFF8A6D0B),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      resolved != null
                          ? resolved!.name
                          : (entry.roomRaw.isEmpty
                              ? 'Choose room'
                              : 'Choose room for "${entry.roomRaw}"'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: resolved != null
                            ? AppTheme.textPrimary
                            : const Color(0xFF8A6D0B),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right,
                      size: 16, color: AppTheme.textSecondary),
                ],
              ),
            ),
          ),
          if (resolved != null && entry.roomRaw.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 2),
              child: Text(
                'from "${entry.roomRaw}"',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

class _IssuesPanel extends StatelessWidget {
  final List<ParseIssue> issues;
  final bool expanded;
  final VoidCallback onToggle;

  const _IssuesPanel(
      {required this.issues, required this.expanded, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
      ),
      child: Column(
        children: [
          ListTile(
            onTap: onToggle,
            leading: const Icon(Icons.info_outline,
                size: 20, color: AppTheme.warning),
            title: Text(
              '${issues.length} ${issues.length == 1 ? "note" : "notes"} '
              'about this import',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary),
            ),
            trailing:
                Icon(expanded ? Icons.expand_less : Icons.expand_more),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: issues
                    .map((i) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('• ${i.message}',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.textPrimary)),
                              if (i.snippet != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 12),
                                  child: Text(
                                    i.snippet!,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textSecondary,
                                        fontFamily: 'monospace'),
                                  ),
                                ),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _FatalBox extends StatelessWidget {
  final List<ParseIssue> issues;

  const _FatalBox({required this.issues});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: issues
            .map((i) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(i.message,
                      style: const TextStyle(
                          color: AppTheme.danger,
                          fontSize: 12.5,
                          height: 1.4)),
                ))
            .toList(),
      ),
    );
  }
}
