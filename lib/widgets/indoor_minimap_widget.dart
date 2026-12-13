import 'dart:math';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/room_short_names.dart';
import '../models/indoor_graph.dart';
import '../services/indoor_pathfinder.dart';
import '../services/indoor_positioning_service.dart';
import 'indoor_map_geometry.dart';

/// Schematic 2D top-down floor map: rooms as rounded boxes laid out along
/// the corridor graph, the active route as a blue dashed line, POI icons,
/// and the user dot with a heading cone. Used both as a compact overlay in
/// the AR screen and (via [IndoorMapView]) as a full-screen map.
///
/// Room boxes are derived from the graph — each room node is drawn offset
/// away from its connected corridor — so no extra per-room geometry data is
/// needed. It is schematic (clarity over survey accuracy), like commercial
/// indoor-nav maps.
class IndoorMinimap extends StatelessWidget {
  final BuildingGraph graph;
  final IndoorRoute? route;
  final PositionEstimate? position;
  final int floor;
  final double size;

  const IndoorMinimap({
    super.key,
    required this.graph,
    required this.floor,
    this.route,
    this.position,
    this.size = 150,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0E1830).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: FloorMapPainter(
                graph: graph,
                route: route,
                position: position,
                floor: floor,
                detailed: false,
              ),
            ),
          ),
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.open_in_full,
                  size: 12, color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen map view: larger [FloorMapPainter] with room labels/icons, a
/// floor switcher, and a turn-by-turn instruction panel. Subscribes to the
/// positioning stream so the user dot stays live while open.
class IndoorMapView extends StatefulWidget {
  final BuildingGraph graph;
  final IndoorRoute route;
  final IndoorPositioningService positioning;

  const IndoorMapView({
    super.key,
    required this.graph,
    required this.route,
    required this.positioning,
  });

  @override
  State<IndoorMapView> createState() => _IndoorMapViewState();
}

class _IndoorMapViewState extends State<IndoorMapView> {
  late int _floor;
  PositionEstimate? _pos;

  @override
  void initState() {
    super.initState();
    _pos = widget.positioning.current;
    _floor = _pos?.floor ?? widget.route.waypoints.first.floor;
    widget.positioning.stream.listen((p) {
      if (!mounted) return;
      setState(() {
        _pos = p;
        _floor = p.floor; // follow the user's floor
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    // Distinct floors the route touches, low → high (shown as switcher).
    final floors = widget.route.floorsVisited.toSet().toList()..sort();
    return Scaffold(
      backgroundColor: const Color(0xFF0B1226),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1226),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text('Map — ${widget.graph.building}'),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: FloorMapPainter(
                      graph: widget.graph,
                      route: widget.route,
                      position: _pos,
                      floor: _floor,
                      detailed: true,
                    ),
                  ),
                ),
                if (floors.length > 1)
                  Positioned(
                    left: 16,
                    top: 16,
                    child: _FloorSwitcher(
                      floors: floors,
                      active: _floor,
                      onSelect: (f) => setState(() => _floor = f),
                    ),
                  ),
              ],
            ),
          ),
          _InstructionPanel(route: widget.route, position: _pos),
        ],
      ),
    );
  }
}

class _FloorSwitcher extends StatelessWidget {
  final List<int> floors;
  final int active;
  final ValueChanged<int> onSelect;

  const _FloorSwitcher({
    required this.floors,
    required this.active,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final f in floors.reversed)
          GestureDetector(
            onTap: () => onSelect(f),
            child: Container(
              width: 44,
              height: 40,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: f == active
                    ? AppTheme.primaryBlue
                    : Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: Center(
                child: Text(
                  f == 0 ? 'G' : 'L$f',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Bottom turn-by-turn list; the instruction for the user's current segment
/// is highlighted.
class _InstructionPanel extends StatelessWidget {
  final IndoorRoute route;
  final PositionEstimate? position;

  const _InstructionPanel({required this.route, this.position});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 180),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF121C36),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.route, color: AppTheme.primaryBlue, size: 18),
              const SizedBox(width: 8),
              Text(
                '${route.totalDistance.round()} m · ${max(1, (route.eta.inSeconds / 60).ceil())} min',
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final ins in route.instructions)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(_iconForTurn(ins.direction),
                            size: 18,
                            color: Colors.white.withValues(alpha: 0.85)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ins.text,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

IconData _iconForTurn(TurnDirection d) {
  switch (d) {
    case TurnDirection.left:
      return Icons.turn_left;
    case TurnDirection.right:
      return Icons.turn_right;
    case TurnDirection.uTurn:
      return Icons.u_turn_left;
    case TurnDirection.stairsUp:
    case TurnDirection.stairsDown:
      return Icons.stairs;
    case TurnDirection.elevatorUp:
    case TurnDirection.elevatorDown:
      return Icons.elevator;
    case TurnDirection.arrive:
      return Icons.place;
    case TurnDirection.straight:
      return Icons.straight;
  }
}

// ── Painter ───────────────────────────────────────────────────────────────

class FloorMapPainter extends CustomPainter {
  final BuildingGraph graph;
  final IndoorRoute? route;
  final PositionEstimate? position;
  final int floor;

  /// Detailed = full-screen (room labels + icons, thicker strokes);
  /// otherwise the compact overlay.
  final bool detailed;

  FloorMapPainter({
    required this.graph,
    required this.floor,
    required this.route,
    required this.position,
    required this.detailed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final nodesOnFloor =
        graph.nodes.values.where((n) => n.floor == floor).toList();
    if (nodesOnFloor.isEmpty) return;

    // Fit this floor's extent (plus room boxes) into the canvas.
    final rooms = <RoomBox>[];
    for (final n in nodesOnFloor) {
      if (n.type == NodeType.room) rooms.add(computeRoomBox(graph, n));
    }

    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    void include(double x, double y) {
      minX = min(minX, x);
      minY = min(minY, y);
      maxX = max(maxX, x);
      maxY = max(maxY, y);
    }

    for (final n in nodesOnFloor) {
      include(n.x, n.y);
    }
    for (final r in rooms) {
      for (final c in r.corners) {
        include(c.dx, c.dy);
      }
    }
    if (!minX.isFinite) return;

    final pad = detailed ? 40.0 : 16.0;
    final w = max(maxX - minX, 1.0);
    final h = max(maxY - minY, 1.0);
    final scale =
        min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h);
    final ox = (size.width - w * scale) / 2;
    final oy = (size.height - h * scale) / 2;
    // Flip y: plan +y (north) is up, canvas y grows down.
    Offset p(double x, double y) =>
        Offset(ox + (x - minX) * scale, size.height - oy - (y - minY) * scale);

    _drawCorridors(canvas, p, scale);
    _drawRooms(canvas, p, scale, rooms);
    if (detailed) _drawCirculation(canvas, p, nodesOnFloor);
    _drawRoute(canvas, p);
    _drawDestination(canvas, p);
    _drawUser(canvas, p);
  }

  void _drawCorridors(Canvas canvas, Offset Function(double, double) p,
      double scale) {
    final corridorPaint = Paint()
      ..color = Colors.white.withValues(alpha: detailed ? 0.18 : 0.14)
      ..strokeWidth = detailed ? 16 : 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final e in graph.edges) {
      final a = graph.nodes[e.fromId]!;
      final b = graph.nodes[e.toId]!;
      if (a.floor != floor || b.floor != floor) continue;
      if (e.kind == EdgeKind.door) continue; // doors aren't corridors
      canvas.drawLine(p(a.x, a.y), p(b.x, b.y), corridorPaint);
    }
  }

  void _drawRooms(Canvas canvas, Offset Function(double, double) p,
      double scale, List<RoomBox> rooms) {
    // (bounds, node, isDest) for the second pass.
    final labels = <(Rect, IndoorNode, bool)>[];
    for (final r in rooms) {
      final isDest = route != null && r.node.id == route!.destination.id;
      final path = Path();
      for (var i = 0; i < r.corners.length; i++) {
        final o = p(r.corners[i].dx, r.corners[i].dy);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      path.close();

      canvas.drawPath(
        path,
        Paint()
          ..color = isDest
              ? AppTheme.primaryBlue.withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: detailed ? 0.10 : 0.08),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = isDest
              ? Colors.white
              : Colors.white.withValues(alpha: 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isDest ? 2 : 1,
      );

      if (detailed) labels.add((path.getBounds(), r.node, isDest));
    }
    // Labels last, so a later room's fill can't cover an earlier one's label.
    for (final l in labels) {
      _drawRoomLabel(canvas, l.$1, l.$2, l.$3);
    }
  }

  void _drawRoomLabel(
      Canvas canvas, Rect rect, IndoorNode node, bool isDest) {
    final label = shortRoomLabel(node);
    if (label.isEmpty || rect.width < 16 || rect.height < 10) return;

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: isDest ? Colors.white : Colors.white.withValues(alpha: 0.85),
          fontSize: 9,
          fontWeight: isDest ? FontWeight.w700 : FontWeight.w600,
          height: 1.1,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: rect.width - 6);

    // Centre it; skip rather than spilling onto the neighbouring rooms.
    if (tp.height > rect.height - 2) return;
    tp.paint(canvas,
        Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2));
  }

  /// Stairs / lift / entrance badges — same codes and palette as the stacked
  /// floors view and the graph editor.
  void _drawCirculation(Canvas canvas, Offset Function(double, double) p,
      List<IndoorNode> nodesOnFloor) {
    for (final n in nodesOnFloor) {
      final m = circulationMarker(n);
      if (m == null) continue;
      final at = p(n.x, n.y);
      final tp = TextPainter(
        text: TextSpan(
            text: m.code,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w800,
                height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      const h = 15.0;
      final w = max(h, tp.width + 9);
      final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: at, width: w, height: h),
          const Radius.circular(h / 2));
      canvas.drawRRect(
          rect, Paint()..color = Colors.white.withValues(alpha: 0.9));
      canvas.drawRRect(rect.deflate(1.2), Paint()..color = m.color);
      tp.paint(canvas, Offset(at.dx - tp.width / 2, at.dy - tp.height / 2));
    }
  }

  void _drawRoute(Canvas canvas, Offset Function(double, double) p) {
    final r = route;
    if (r == null) return;
    final paint = Paint()
      ..color = const Color(0xFF3B9EFF)
      ..strokeWidth = detailed ? 4 : 3
      ..strokeCap = StrokeCap.round;
    for (final seg in r.segments) {
      if (seg.isVertical || seg.from.floor != floor) continue;
      _dashedLine(canvas, p(seg.from.x, seg.from.y),
          p(seg.to.x, seg.to.y), paint,
          dash: detailed ? 9 : 6, gap: detailed ? 6 : 4);
    }
  }

  void _drawDestination(Canvas canvas, Offset Function(double, double) p) {
    final dest = route?.destination;
    if (dest == null || dest.floor != floor) return;
    final c = p(dest.x, dest.y);
    final r = detailed ? 9.0 : 6.0;
    canvas.drawCircle(
        c, r + 2, Paint()..color = Colors.white);
    canvas.drawCircle(c, r, Paint()..color = AppTheme.danger);
    // Little pin tail.
    final tail = Path()
      ..moveTo(c.dx - r * 0.7, c.dy + r * 0.4)
      ..lineTo(c.dx, c.dy + r * 1.8)
      ..lineTo(c.dx + r * 0.7, c.dy + r * 0.4)
      ..close();
    canvas.drawPath(tail, Paint()..color = AppTheme.danger);
  }

  void _drawUser(Canvas canvas, Offset Function(double, double) p) {
    final pos = position;
    if (pos == null || pos.floor != floor) return;
    final c = p(pos.x, pos.y);
    final rad = pos.headingDeg * pi / 180;
    final dir = Offset(sin(rad), -cos(rad));
    final len = detailed ? 26.0 : 18.0;
    final wide = detailed ? 10.0 : 7.0;
    final cone = Path()
      ..moveTo(c.dx, c.dy)
      ..lineTo(c.dx + dir.dx * len - dir.dy * wide,
          c.dy + dir.dy * len + dir.dx * wide)
      ..lineTo(c.dx + dir.dx * len + dir.dy * wide,
          c.dy + dir.dy * len - dir.dx * wide)
      ..close();
    canvas.drawPath(
        cone, Paint()..color = AppTheme.primaryBlue.withValues(alpha: 0.30));
    final r = detailed ? 7.0 : 5.0;
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = AppTheme.primaryBlue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(covariant FloorMapPainter old) =>
      old.position != position ||
      old.route != route ||
      old.floor != floor ||
      old.detailed != detailed;
}

// Standalone dashed-line helper (top-level so the painter stays lean).
void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint,
    {double dash = 6, double gap = 4}) {
  final total = (b - a).distance;
  if (total == 0) return;
  final dir = (b - a) / total;
  var d = 0.0;
  while (d < total) {
    final start = a + dir * d;
    final end = a + dir * min(d + dash, total);
    canvas.drawLine(start, end, paint);
    d += dash + gap;
  }
}
