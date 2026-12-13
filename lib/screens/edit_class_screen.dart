import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/room_matcher.dart';
import '../models/location.dart';
import '../models/timetable_entry.dart';
import '../services/timetable_service.dart';
import '../widgets/room_picker_sheet.dart';

/// Add or edit one class. Same shape as AddLocationScreen: plain controllers
/// with manual validation into [_error] (no Form/GlobalKey), a [_saving] flag
/// driving the AppBar action, and a nullable [editEntry] for the edit mode.
class EditClassScreen extends StatefulWidget {
  final TimetableEntry? editEntry;

  /// Preselects the day when opened from a specific tab of the weekly view.
  final int? initialWeekday;

  const EditClassScreen({super.key, this.editEntry, this.initialWeekday});

  @override
  State<EditClassScreen> createState() => _EditClassScreenState();
}

const List<String> _kActivities = [
  'LECTURE',
  'TUTORIAL',
  'LAB',
  'SEMINAR',
  'WORKSHOP',
  'EXAM',
  'OTHER',
];

class _EditClassScreenState extends State<EditClassScreen> {
  final _codeCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();

  String _activity = 'LECTURE';
  int _weekday = DateTime.monday;
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 11, minute: 0);

  String _roomRaw = '';
  String? _roomLocationId;
  bool _isOnline = false;

  String? _error;
  bool _saving = false;

  bool get _isEdit => widget.editEntry != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editEntry;
    if (e != null) {
      _codeCtrl.text = e.code;
      _titleCtrl.text = e.title ?? '';
      _activity = _kActivities.contains(e.activity) ? e.activity : 'OTHER';
      _weekday = e.weekday;
      _start = TimeOfDay(hour: e.startMin ~/ 60, minute: e.startMin % 60);
      _end = TimeOfDay(hour: e.endMin ~/ 60, minute: e.endMin % 60);
      _roomRaw = e.roomRaw;
      _roomLocationId = e.roomLocationId;
      _isOnline = e.isOnline;
    } else if (widget.initialWeekday != null) {
      _weekday = widget.initialWeekday!;
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  int get _startMin => _start.hour * 60 + _start.minute;
  int get _endMin => _end.hour * 60 + _end.minute;

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
        // Keep the end sane rather than silently saving a negative duration.
        if (_endMin <= _startMin) {
          final e = _startMin + 60;
          _end = TimeOfDay(hour: (e ~/ 60) % 24, minute: e % 60);
        }
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _pickRoom() async {
    final loc = await showRoomPicker(
      context,
      initialQuery: _roomRaw.isEmpty ? null : normalizeRoom(_roomRaw),
      suggestedIds: _roomLocationId == null ? const [] : [_roomLocationId!],
    );
    if (loc == null) return;
    setState(() {
      _roomLocationId = loc.id;
      _roomRaw = loc.name;
    });
  }

  Future<void> _save() async {
    final code = _codeCtrl.text.trim();
    final title = _titleCtrl.text.trim();

    if (code.isEmpty && title.isEmpty) {
      setState(() => _error = 'Enter a course code or a class name.');
      return;
    }
    if (_endMin <= _startMin) {
      setState(() => _error = 'The end time must be after the start time.');
      return;
    }

    setState(() {
      _error = null;
      _saving = true;
    });

    final existing = widget.editEntry;
    final entry = existing != null
        ? existing.copyWith(
            code: code,
            title: title.isEmpty ? null : title,
            activity: _activity,
            weekday: _weekday,
            startMin: _startMin,
            endMin: _endMin,
            roomRaw: _roomRaw,
            roomLocationId: _roomLocationId,
            clearRoomLocationId: _roomLocationId == null,
            needsReview: false,
            isOnline: _isOnline,
          )
        : TimetableEntry(
            id: _newId(code.isEmpty ? title : code),
            code: code,
            title: title.isEmpty ? null : title,
            activity: _activity,
            weekday: _weekday,
            startMin: _startMin,
            endMin: _endMin,
            roomRaw: _roomRaw,
            roomLocationId: _roomLocationId,
            isOnline: _isOnline,
          );

    try {
      await TimetableService.add(entry);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Class updated' : 'Class added'),
          backgroundColor: AppTheme.success,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save: $e';
      });
    }
  }

  String _newId(String seed) {
    final slug = seed
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${slug.isEmpty ? 'class' : slug}_'
        '${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  Widget build(BuildContext context) {
    final matched = locationForId(_roomLocationId);

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        title: Text(_isEdit ? 'Edit Class' : 'Add Class',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                ),
              ),
            )
          else
            TextButton(
              onPressed: _save,
              child: const Text('Save',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: AppTheme.danger, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error!,
                        style: const TextStyle(
                            color: AppTheme.danger, fontSize: 13)),
                  ),
                ],
              ),
            ),

          _label('Course code'),
          TextField(
            controller: _codeCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'e.g. WIG3004'),
          ),
          const SizedBox(height: 16),

          _label('Class name (optional)'),
          TextField(
            controller: _titleCtrl,
            decoration:
                const InputDecoration(hintText: 'e.g. Software Engineering'),
          ),
          const SizedBox(height: 16),

          _label('Activity'),
          DropdownButtonFormField<String>(
            initialValue: _activity,
            decoration: const InputDecoration(),
            items: _kActivities
                .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                .toList(),
            onChanged: (v) => setState(() => _activity = v ?? 'LECTURE'),
          ),
          const SizedBox(height: 20),

          _label('Day'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(7, (i) {
              final day = i + 1;
              final selected = day == _weekday;
              return ChoiceChip(
                label: Text(weekdayShort(day)),
                selected: selected,
                onSelected: (_) => setState(() => _weekday = day),
                showCheckmark: false,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : AppTheme.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                selectedColor: AppTheme.primaryNavy,
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFEEF2FF), width: 1.5),
              );
            }),
          ),
          const SizedBox(height: 20),

          _label('Time'),
          Row(
            children: [
              Expanded(
                child: _TimeBox(
                  caption: 'Starts',
                  value: formatMinutes(_startMin),
                  onTap: () => _pickTime(isStart: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TimeBox(
                  caption: 'Ends',
                  value: formatMinutes(_endMin),
                  onTap: () => _pickTime(isStart: false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          _label('Room'),
          SwitchListTile.adaptive(
            value: _isOnline,
            onChanged: (v) => setState(() => _isOnline = v),
            contentPadding: EdgeInsets.zero,
            title: const Text('Online class',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary)),
            subtitle: const Text(
              'No room needed — the card stops asking for one.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
            activeThumbColor: AppTheme.primaryNavy,
          ),
          // The room row stays reachable when online is on: a hybrid class
          // still has a venue worth remembering, and turning the switch back
          // off shouldn't have silently discarded it.
          const SizedBox(height: 4),
          _RoomBox(
            roomRaw: _roomRaw,
            matched: matched,
            onTap: _pickRoom,
            onClear: _roomRaw.isEmpty
                ? null
                : () => setState(() {
                      _roomRaw = '';
                      _roomLocationId = null;
                    }),
          ),
          const SizedBox(height: 8),
          Text(
            _isOnline
                ? "This class won't show a Navigate button. Any room you set "
                    'here is still remembered.'
                : 'Picking a room from the list is what makes the Navigate '
                    'button work on this class.',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
      );
}

class _TimeBox extends StatelessWidget {
  final String caption;
  final String value;
  final VoidCallback onTap;

  const _TimeBox(
      {required this.caption, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEEF2FF), width: 1.5),
        ),
        child: Row(
          children: [
            const Icon(Icons.schedule,
                size: 18, color: AppTheme.primaryBlue),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(caption,
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 11)),
                Text(value,
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomBox extends StatelessWidget {
  final String roomRaw;
  final CampusLocation? matched;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _RoomBox({
    required this.roomRaw,
    required this.matched,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasRoom = roomRaw.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: matched == null && hasRoom
                ? AppTheme.warning.withValues(alpha: 0.5)
                : const Color(0xFFEEF2FF),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Icon(
              matched != null
                  ? Icons.meeting_room_outlined
                  : Icons.help_outline,
              size: 20,
              color: matched != null ? AppTheme.primaryBlue : AppTheme.warning,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasRoom ? roomRaw : 'Choose a room',
                    style: TextStyle(
                      color: hasRoom
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (matched != null)
                    Text(
                      '${matched!.building}  •  ${matched!.floorLabel}',
                      style: const TextStyle(
                          color: AppTheme.textSecondary, fontSize: 12),
                    )
                  else if (hasRoom)
                    const Text(
                      'Not linked to a place — Navigate is unavailable',
                      style:
                          TextStyle(color: AppTheme.warning, fontSize: 12),
                    ),
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                onPressed: onClear,
                icon: const Icon(Icons.close,
                    size: 18, color: AppTheme.textSecondary),
                tooltip: 'Clear',
              ),
            const Icon(Icons.chevron_right, color: AppTheme.textSecondary),
          ],
        ),
      ),
    );
  }
}
