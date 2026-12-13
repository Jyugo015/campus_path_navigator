import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../data/floor_plan_data.dart';

class Indoor3DMapWidget extends StatefulWidget {
  final String building;
  final int initialFloor;

  const Indoor3DMapWidget({
    super.key,
    required this.building,
    this.initialFloor = 0,
  });

  @override
  State<Indoor3DMapWidget> createState() => _Indoor3DMapWidgetState();
}

class _Indoor3DMapWidgetState extends State<Indoor3DMapWidget> {
  late int _activeFloorIdx;

  @override
  void initState() {
    super.initState();
    final floors = buildingFloorPlans[widget.building] ?? [];
    _activeFloorIdx = floorIndexFor(widget.building, widget.initialFloor)
        .clamp(0, floors.isEmpty ? 0 : floors.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final floors = buildingFloorPlans[widget.building];
    if (floors == null || floors.isEmpty) return const SizedBox.shrink();

    final activeFloor = floors[_activeFloorIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 3D building view + floor selector
        SizedBox(
          height: 220,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Left: floor selector buttons (highest floor on top)
              _FloorSelector(
                floors: floors,
                activeIndex: _activeFloorIdx,
                onSelect: (i) => setState(() => _activeFloorIdx = i),
              ),
              const SizedBox(width: 16),
              // Right: isometric building visualization
              Expanded(
                child: _Building3DView(
                  floors: floors,
                  activeFloor: _activeFloorIdx,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Room list for the selected floor
        Text(
          'Rooms on ${activeFloor.label}',
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: activeFloor.rooms.map((r) => _RoomChip(room: r)).toList(),
        ),
      ],
    );
  }
}

// ── Floor selector (left column) ──────────────────────────────────────────────

class _FloorSelector extends StatelessWidget {
  final List<FloorData> floors;
  final int activeIndex;
  final ValueChanged<int> onSelect;

  const _FloorSelector({
    required this.floors,
    required this.activeIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: List.generate(floors.length, (i) {
        // Render highest floor first (top of column = top of building)
        final floorIdx = floors.length - 1 - i;
        final floor = floors[floorIdx];
        final isActive = floorIdx == activeIndex;

        return GestureDetector(
          onTap: () => onSelect(floorIdx),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 38,
            height: 38,
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: isActive ? AppTheme.primaryNavy : const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isActive
                    ? AppTheme.primaryNavy
                    : const Color(0xFFCDD8F0),
                width: 1.5,
              ),
            ),
            child: Center(
              child: Text(
                floor.level.toString(),
                style: TextStyle(
                  color: isActive ? Colors.white : AppTheme.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

// ── Isometric building view (CustomPainter) ───────────────────────────────────

class _Building3DView extends StatelessWidget {
  final List<FloorData> floors;
  final int activeFloor;

  const _Building3DView({
    required this.floors,
    required this.activeFloor,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BuildingPainter(
        floorCount: floors.length,
        activeFloor: activeFloor,
        floorLabels: floors.map((f) => f.label).toList(),
      ),
      size: const Size(double.infinity, 220),
    );
  }
}

class _BuildingPainter extends CustomPainter {
  final int floorCount;
  final int activeFloor;
  final List<String> floorLabels;

  // Slab geometry constants
  static const double _slabH = 18.0;
  static const double _sideH = 7.0;
  static const double _tilt = 26.0;
  static const double _spacing = 62.0;
  static const double _activeLift = 14.0;
  static const double _baseY = 210.0;

  _BuildingPainter({
    required this.floorCount,
    required this.activeFloor,
    required this.floorLabels,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final W = size.width;

    for (int i = 0; i < floorCount; i++) {
      final isActive = i == activeFloor;
      final lift = isActive ? _activeLift : 0.0;
      final y = _baseY - i * _spacing - lift;

      final topFaceColor = isActive
          ? const Color(0xFF1565C0)
          : const Color(0xFFB8C8E8);
      final sideFaceColor = isActive
          ? const Color(0xFF0A3D8F)
          : const Color(0xFF8FA8CC);
      final borderColor = isActive
          ? const Color(0xFF0D47A1)
          : const Color(0xFF7A9ABF);

      // Top face: parallelogram (left side vertical, right side tilted up)
      final topPath = Path()
        ..moveTo(0, y)
        ..lineTo(W, y - _tilt)
        ..lineTo(W, y - _tilt + _slabH)
        ..lineTo(0, y + _slabH)
        ..close();

      canvas.drawPath(topPath, Paint()..color = topFaceColor);
      canvas.drawPath(
        topPath,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );

      // Front side face (depth illusion below the top face)
      final sidePath = Path()
        ..moveTo(0, y + _slabH)
        ..lineTo(W, y - _tilt + _slabH)
        ..lineTo(W, y - _tilt + _slabH + _sideH)
        ..lineTo(0, y + _slabH + _sideH)
        ..close();

      canvas.drawPath(sidePath, Paint()..color = sideFaceColor);

      // Floor label on the left edge of the top face
      final labelPainter = TextPainter(
        text: TextSpan(
          text: floorLabels[i],
          style: TextStyle(
            color: isActive
                ? Colors.white
                : const Color(0xFF4A6080),
            fontSize: 9,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: W * 0.4);

      labelPainter.paint(canvas, Offset(6, y + 3));
    }
  }

  @override
  bool shouldRepaint(_BuildingPainter old) =>
      old.activeFloor != activeFloor || old.floorCount != floorCount;
}

// ── Room chip (shown below the 3D view) ───────────────────────────────────────

class _RoomChip extends StatelessWidget {
  final RoomInfo room;

  const _RoomChip({required this.room});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDDE3EE), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            room.name,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (room.nameBm.isNotEmpty)
            Text(
              room.nameBm,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 10,
              ),
            ),
        ],
      ),
    );
  }
}
