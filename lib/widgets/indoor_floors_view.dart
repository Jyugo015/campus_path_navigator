import 'dart:math';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/floor_plan_data.dart';
import '../data/room_short_names.dart';
import '../models/indoor_graph.dart';
import 'indoor_map_geometry.dart';

/// Stacked isometric view of a building's floors (each floor a tilted plane
/// with its rooms), plus a tap-to-flatten single-floor plan. The optional
/// [destination] node is marked with a pin. Uses the real traced graph.
class IndoorFloorsView extends StatefulWidget {
  final BuildingGraph graph;
  final IndoorNode? destination;

  const IndoorFloorsView({
    super.key,
    required this.graph,
    this.destination,
  });

  @override
  State<IndoorFloorsView> createState() => _IndoorFloorsViewState();
}

class _IndoorFloorsViewState extends State<IndoorFloorsView> {
  // null => stacked overview; a floor number => that floor's flat plan.
  int? _selectedFloor;

  @override
  void initState() {
    super.initState();
    // With a destination, open straight on its floor — that's the thing the
    // user came to see, and the flat plan has no occlusion at all.
    _selectedFloor = widget.destination?.floor;
  }

  @override
  void didUpdateWidget(IndoorFloorsView old) {
    super.didUpdateWidget(old);
    if (widget.destination?.id != old.destination?.id) {
      _selectedFloor = widget.destination?.floor;
    }
  }

  static const _isoParams = _IsoParams(
      rotA: -0.32, tilt: 0.60, gapWorld: 15, showLabels: false);
  static const _flatParams =
      _IsoParams(rotA: 0, tilt: 1, gapWorld: 0, showLabels: true);

  List<int> get _floors =>
      widget.graph.nodes.values.map((n) => n.floor).toSet().toList()..sort();

  String _floorLabel(int f) {
    final plans = buildingFloorPlans[widget.graph.building];
    final match = plans?.where((p) => p.level == f);
    if (match != null && match.isNotEmpty) return match.first.label;
    return f == 0 ? 'Ground' : 'Level $f';
  }

  String _floorShort(int f) => f == 0 ? 'G' : 'L$f';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 320,
      child: _selectedFloor == null ? _buildOverview() : _buildFlat(),
    );
  }

  // ── Stacked overview ────────────────────────────────────────────────
  Widget _buildOverview() {
    final floors = _floors;
    // The badge sits in the left column, above the floor rail, so "Block B"
    // and the L2/L1/G buttons share the same left edge.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BuildingBadge(
          building: widget.graph.building,
          destination: widget.destination,
          floorLabel: _floorLabel,
        ),
        const SizedBox(height: 8),
        Expanded(child: _buildOverviewBody(floors)),
      ],
    );
  }

  Widget _buildOverviewBody(List<int> floors) {
    return Row(
      children: [
        _FloorRail(
          floors: floors,
          active: null,
          shortLabel: _floorShort,
          onTap: (f) => setState(() => _selectedFloor = f),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final size = Size(c.maxWidth, c.maxHeight);
              final proj = _project(size, floors, _isoParams);
              return GestureDetector(
                onTapUp: (d) {
                  // Hit-test top floor first (drawn last / in front).
                  for (final pf in proj.floors.reversed) {
                    if (pf.plane.contains(d.localPosition)) {
                      setState(() => _selectedFloor = pf.floor);
                      return;
                    }
                  }
                },
                child: CustomPaint(
                  size: size,
                  painter: _FloorsPainter(
                    proj: proj,
                    params: _isoParams,
                    floorLabel: _floorShort,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Flat single floor ───────────────────────────────────────────────
  Widget _buildFlat() {
    final floors = _floors;
    final f = _selectedFloor!;
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.arrow_back, size: 20),
              color: AppTheme.primaryNavy,
              onPressed: () => setState(() => _selectedFloor = null),
              tooltip: 'Back to 3D view',
            ),
            Flexible(
              child: Text(_floorLabel(f),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.textPrimary)),
            ),
            const Spacer(),
            for (final ff in floors)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: _FloorChip(
                  label: _floorShort(ff),
                  active: ff == f,
                  onTap: () => setState(() => _selectedFloor = ff),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final size = Size(c.maxWidth, c.maxHeight);
              final proj = _project(size, floors, _flatParams, onlyFloor: f);
              return Stack(
                children: [
                  CustomPaint(
                    size: size,
                    painter: _FloorsPainter(
                      proj: proj,
                      params: _flatParams,
                      floorLabel: _floorShort,
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _ZoomButton(onTap: () => _openZoom(f)),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  void _openZoom(int floor) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _FloorZoomScreen(
        graph: widget.graph,
        destination: widget.destination,
        floor: floor,
        title: '${widget.graph.building} — ${_floorLabel(floor)}',
      ),
    ));
  }

  // ── Projection (world → screen), two-pass fit ───────────────────────
  _Projection _project(Size size, List<int> floors, _IsoParams pr,
          {int? onlyFloor}) =>
      _projectFloors(widget.graph, widget.destination, size, floors, pr,
          onlyFloor: onlyFloor);
}

/// Projects [floors] of [g] into screen space for [_FloorsPainter].
/// Top-level so the zoom screen can reuse it.
_Projection _projectFloors(BuildingGraph g, IndoorNode? destNode, Size size,
    List<int> floors, _IsoParams pr,
    {int? onlyFloor}) {
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final n in g.nodes.values) {
      minX = min(minX, n.x);
      minY = min(minY, n.y);
      maxX = max(maxX, n.x);
      maxY = max(maxY, n.y);
    }
    final cx0 = (minX + maxX) / 2, cy0 = (minY + maxY) / 2;
    final cosA = cos(pr.rotA), sinA = sin(pr.rotA);

    List<double> world(double mx, double my, int fi) {
      final dx = mx - cx0, dy = my - cy0;
      final rx = dx * cosA - dy * sinA;
      final ry = dx * sinA + dy * cosA;
      return [rx, -ry * pr.tilt - fi * pr.gapWorld];
    }

    final showFloors = onlyFloor != null ? [onlyFloor] : floors;

    // Per-floor raw data + world-space bounds accumulation.
    var wMinX = double.infinity, wMinY = double.infinity;
    var wMaxX = -double.infinity, wMaxY = -double.infinity;
    void acc(List<double> w) {
      wMinX = min(wMinX, w[0]);
      wMinY = min(wMinY, w[1]);
      wMaxX = max(wMaxX, w[0]);
      wMaxY = max(wMaxY, w[1]);
    }

    // One footprint shared by EVERY floor — the union of all floors' content.
    // Sizing each plane to its own floor made the stack look like a wedding
    // cake (Block B level 2 has few rooms, all in the east wing), and it also
    // rescaled the plan when switching floors in the flat view.
    var pMinX = double.infinity, pMinY = double.infinity;
    var pMaxX = -double.infinity, pMaxY = -double.infinity;
    void inc(double x, double y) {
      pMinX = min(pMinX, x);
      pMinY = min(pMinY, y);
      pMaxX = max(pMaxX, x);
      pMaxY = max(pMaxY, y);
    }

    final roomsByFloor = <int, List<RoomBox>>{};
    for (final f in showFloors) {
      final rooms = g.nodes.values
          .where((n) => n.floor == f && n.type == NodeType.room)
          .map((n) => computeRoomBox(g, n))
          .toList();
      roomsByFloor[f] = rooms;
    }
    for (final n in g.nodes.values) {
      inc(n.x, n.y);
    }
    for (final f in floors) {
      for (final n in g.nodes.values
          .where((n) => n.floor == f && n.type == NodeType.room)) {
        for (final c in computeRoomBox(g, n).corners) {
          inc(c.dx, c.dy);
        }
      }
    }
    if (!pMinX.isFinite) return _Projection(const []);
    const mp = 2.0; // pad the plane slightly beyond content
    pMinX -= mp;
    pMinY -= mp;
    pMaxX += mp;
    pMaxY += mp;

    final raw = <_FloorRaw>[];
    for (final f in showFloors) {
      final fi = onlyFloor != null ? 0 : floors.indexOf(f);
      for (final c in [
        [pMinX, pMinY],
        [pMaxX, pMinY],
        [pMaxX, pMaxY],
        [pMinX, pMaxY],
      ]) {
        acc(world(c[0], c[1], fi));
      }
      raw.add(_FloorRaw(
          f, fi, roomsByFloor[f] ?? const [], pMinX, pMinY, pMaxX, pMaxY));
    }

    final pad = pr.showLabels ? 22.0 : 26.0;
    final spanX = max(wMaxX - wMinX, 1e-6), spanY = max(wMaxY - wMinY, 1e-6);
    final scale = min((size.width - 2 * pad) / spanX,
        (size.height - 2 * pad) / spanY);
    final offX = (size.width - spanX * scale) / 2;
    final offY = (size.height - spanY * scale) / 2;
    Offset screen(double mx, double my, int fi) {
      final w = world(mx, my, fi);
      return Offset((w[0] - wMinX) * scale + offX,
          (w[1] - wMinY) * scale + offY);
    }

    final projected = <_PFloor>[];
    for (final fr in raw) {
      final plane = Path()
        ..moveTo0(screen(fr.minX, fr.minY, fr.idx))
        ..line(screen(fr.maxX, fr.minY, fr.idx))
        ..line(screen(fr.maxX, fr.maxY, fr.idx))
        ..line(screen(fr.minX, fr.maxY, fr.idx))
        ..close();

      final rooms = <_PRoom>[];
      for (final b in fr.rooms) {
        final path = Path();
        for (var i = 0; i < b.corners.length; i++) {
          final o = screen(b.corners[i].dx, b.corners[i].dy, fr.idx);
          if (i == 0) {
            path.moveTo(o.dx, o.dy);
          } else {
            path.lineTo(o.dx, o.dy);
          }
        }
        path.close();
        rooms.add(_PRoom(b, path, b.node.id == destNode?.id));
      }

      final corridors = <List<Offset>>[];
      for (final e in g.edges) {
        if (e.kind == EdgeKind.door) continue;
        final a = g.nodes[e.fromId], b = g.nodes[e.toId];
        if (a == null || b == null) continue;
        if (a.floor != fr.floor || b.floor != fr.floor) continue;
        corridors.add(
            [screen(a.x, a.y, fr.idx), screen(b.x, b.y, fr.idx)]);
      }

      // Stairs / lift / entrance badges.
      final markers = <_PMarker>[];
      for (final n in g.nodes.values) {
        if (n.floor != fr.floor) continue;
        final m = circulationMarker(n);
        if (m == null) continue;
        markers.add(
            _PMarker(screen(n.x, n.y, fr.idx), m.code, m.color));
      }

      Offset? dest;
      if (destNode != null && destNode.floor == fr.floor) {
        dest = screen(destNode.x, destNode.y, fr.idx);
      }

      projected.add(_PFloor(
        floor: fr.floor,
        plane: plane,
        rooms: rooms,
        corridors: corridors,
        markers: markers,
        dest: dest,
        labelAt: screen(fr.minX, fr.maxY, fr.idx),
        // Glass only makes sense in the stack, where an upper floor can cover
        // the target. A focused single floor is always fully opaque.
        opacity: onlyFloor == null &&
                destNode != null &&
                fr.floor > destNode.floor
            ? 0.32
            : 1,
      ));
    }
  return _Projection(projected);
}

// ── Zoomed single-floor plan (full room names) ────────────────────────

/// Full-screen, pinch-zoomable plan of one floor. The plan is painted onto a
/// canvas [_zoomFactor]× the viewport so the room quads are large enough for
/// the full room names to fit — the inline map only has space for the short
/// codes from [kRoomShortNames].
class _FloorZoomScreen extends StatefulWidget {
  final BuildingGraph graph;
  final IndoorNode? destination;
  final int floor;
  final String title;

  const _FloorZoomScreen({
    required this.graph,
    required this.destination,
    required this.floor,
    required this.title,
  });

  static const zoomFactor = 2.5;

  @override
  State<_FloorZoomScreen> createState() => _FloorZoomScreenState();
}

class _FloorZoomScreenState extends State<_FloorZoomScreen> {
  static const _params = _IsoParams(
      rotA: 0, tilt: 1, gapWorld: 0, showLabels: true, shortLabels: false);

  // Start scaled down by zoomFactor so the whole floor is visible on open;
  // pinching in reveals the full room names the oversized canvas painted.
  late final _controller = TransformationController(
      Matrix4.diagonal3Values(1 / _FloorZoomScreen.zoomFactor,
          1 / _FloorZoomScreen.zoomFactor, 1));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final floors =
        widget.graph.nodes.values.map((n) => n.floor).toSet().toList()..sort();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text(widget.title)),
      body: LayoutBuilder(
        builder: (context, c) {
          const z = _FloorZoomScreen.zoomFactor;
          final size = Size(c.maxWidth * z, c.maxHeight * z);
          final proj = _projectFloors(
              widget.graph, widget.destination, size, floors, _params,
              onlyFloor: widget.floor);
          return InteractiveViewer(
            transformationController: _controller,
            minScale: 1 / z,
            maxScale: 4,
            boundaryMargin: const EdgeInsets.all(40),
            constrained: false,
            child: CustomPaint(
              size: size,
              painter: _FloorsPainter(
                proj: proj,
                params: _params,
                floorLabel: (f) => f == 0 ? 'G' : 'L$f',
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Top-left badge naming the building, and — when a destination is set —
/// which floor of it the target sits on.
class _BuildingBadge extends StatelessWidget {
  final String building;
  final IndoorNode? destination;
  final String Function(int) floorLabel;

  const _BuildingBadge({
    required this.building,
    required this.destination,
    required this.floorLabel,
  });

  @override
  Widget build(BuildContext context) {
    final dest = destination;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDDE3EE)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dest != null)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 6),
              decoration: const BoxDecoration(
                  color: AppTheme.danger, shape: BoxShape.circle),
            ),
          Text(
            dest == null
                ? building
                : '$building · ${floorLabel(dest.floor)}',
            style: const TextStyle(
              color: AppTheme.primaryNavy,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ZoomButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(Icons.zoom_in, size: 22, color: AppTheme.primaryNavy),
        ),
      ),
    );
  }
}

// ── Small UI bits ─────────────────────────────────────────────────────

class _FloorRail extends StatelessWidget {
  final List<int> floors;
  final int? active;
  final String Function(int) shortLabel;
  final ValueChanged<int> onTap;
  const _FloorRail({
    required this.floors,
    required this.active,
    required this.shortLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final f in floors.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _FloorChip(
              label: shortLabel(f),
              active: f == active,
              onTap: () => onTap(f),
            ),
          ),
      ],
    );
  }
}

class _FloorChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _FloorChip(
      {required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppTheme.primaryNavy : const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
              color: active ? AppTheme.primaryNavy : const Color(0xFFCDD8F0),
              width: 1.5),
        ),
        child: Text(label,
            style: TextStyle(
                color: active ? Colors.white : AppTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
      ),
    );
  }
}

// ── Projection data ───────────────────────────────────────────────────

class _IsoParams {
  final double rotA, tilt, gapWorld;
  final bool showLabels;

  /// Room labels use the short code (DK1, LR) instead of the full name.
  /// Only the zoomed-in view has space for full names.
  final bool shortLabels;
  const _IsoParams(
      {required this.rotA,
      required this.tilt,
      required this.gapWorld,
      required this.showLabels,
      this.shortLabels = true});
}

class _FloorRaw {
  final int floor, idx;
  final List<RoomBox> rooms;
  final double minX, minY, maxX, maxY;
  _FloorRaw(this.floor, this.idx, this.rooms, this.minX, this.minY, this.maxX,
      this.maxY);
}

class _PRoom {
  final RoomBox box;
  final Path path;
  final bool isDest;
  _PRoom(this.box, this.path, this.isDest);
}

/// A stairs / lift / entrance badge placed on a floor.
class _PMarker {
  final Offset at;
  final String code;
  final Color color;
  _PMarker(this.at, this.code, this.color);
}

class _PFloor {
  final int floor;
  final Path plane;
  final List<_PRoom> rooms;
  final List<List<Offset>> corridors;
  final List<_PMarker> markers;
  final Offset? dest;
  final Offset labelAt;

  /// Floors stacked ABOVE the destination are drawn like frosted glass, so the
  /// highlighted room below shows through instead of being hidden (or, worse,
  /// painted on top of them and appearing to float on the wrong floor).
  final double opacity;

  _PFloor({
    required this.floor,
    required this.plane,
    required this.rooms,
    required this.corridors,
    required this.markers,
    required this.dest,
    required this.labelAt,
    this.opacity = 1,
  });
}

class _Projection {
  final List<_PFloor> floors;
  _Projection(this.floors);
}

// ── Painter ───────────────────────────────────────────────────────────

class _FloorsPainter extends CustomPainter {
  final _Projection proj;
  final _IsoParams params;
  final String Function(int) floorLabel;

  _FloorsPainter(
      {required this.proj, required this.params, required this.floorLabel});

  static const _planeFill = Color(0xFFE8EEF9);
  static const _planeBorder = Color(0xFFB7C6E0);
  static const _corridor = Color(0xFFCBD6E8);
  static const _roomFill = Colors.white;
  static const _roomBorder = Color(0xFFB4C2DA);

  @override
  void paint(Canvas canvas, Size size) {
    // Lowest floor first so higher floors overlap in front.
    for (final pf in proj.floors) {
      // A whole floor fades as one group — per-shape alpha would double-blend
      // where rooms sit on the plane.
      final glass = pf.opacity < 1;
      if (glass) {
        canvas.saveLayer(pf.plane.getBounds().inflate(24),
            Paint()..color = Colors.white.withValues(alpha: pf.opacity));
      }

      // Floor plane.
      canvas.drawPath(pf.plane, Paint()..color = _planeFill);
      canvas.drawPath(
          pf.plane,
          Paint()
            ..color = _planeBorder
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);

      // Corridors.
      final cp = Paint()
        ..color = _corridor
        ..strokeWidth = params.showLabels ? 10 : 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final seg in pf.corridors) {
        canvas.drawLine(seg[0], seg[1], cp);
      }

      // Rooms.
      for (final r in pf.rooms) {
        canvas.drawPath(
            r.path,
            Paint()
              ..color = r.isDest
                  ? AppTheme.primaryBlue
                  : _roomFill.withValues(alpha: 0.92));
        canvas.drawPath(
            r.path,
            Paint()
              ..color = r.isDest ? Colors.white : _roomBorder
              ..style = PaintingStyle.stroke
              ..strokeWidth = r.isDest ? 2 : 1);
      }

      // Labels in a second pass, so a later room's fill can't cover the
      // label of one drawn before it.
      if (params.showLabels) {
        for (final r in pf.rooms) {
          _label(canvas, r);
        }
      }

      // Stairs / lift / entrance, on top of the rooms they sit against.
      for (final m in pf.markers) {
        _marker(canvas, m);
      }

      // Floor chip on the plane.
      _floorTag(canvas, pf);

      if (glass) canvas.restore();
    }

    // The room highlight stays in its own floor's layer (so it reads as being
    // UNDER the glass floors above it), but the pin is always drawn last —
    // a marker that can be occluded is a marker you can miss.
    for (final pf in proj.floors) {
      if (pf.dest != null) _pin(canvas, pf.dest!);
    }
  }

  void _label(Canvas canvas, _PRoom r) {
    // Center of the projected room quad.
    final b = r.path.getBounds();
    final node = r.box.node;
    final name = params.shortLabels
        ? shortRoomLabel(node)
        : (node.name ?? node.roomName ?? '');
    if (name.isEmpty || b.width < 14 || b.height < 10) return;
    final tp = TextPainter(
      text: TextSpan(
          text: name,
          style: TextStyle(
              color: r.isDest ? Colors.white : AppTheme.textPrimary,
              fontSize: params.shortLabels ? 8.5 : 10,
              fontWeight: r.isDest ? FontWeight.w700 : FontWeight.w600,
              height: 1.1)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: b.width - 4);
    // Centre it; skip entirely rather than spilling onto a neighbouring room.
    if (tp.height > b.height - 2) return;
    tp.paint(canvas,
        Offset(b.center.dx - tp.width / 2, b.center.dy - tp.height / 2));
  }

  /// Coloured pill with a short code — S (stairs), L (lift), IN (entrance).
  /// A white ring keeps it legible over a room fill or a corridor.
  void _marker(Canvas canvas, _PMarker m) {
    final big = params.showLabels;
    final tp = TextPainter(
      text: TextSpan(
          text: m.code,
          style: TextStyle(
              color: Colors.white,
              fontSize: big ? 8 : 6.5,
              fontWeight: FontWeight.w800,
              height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    final h = big ? 15.0 : 11.0;
    final w = max(h, tp.width + (big ? 9 : 7));
    final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: m.at, width: w, height: h),
        Radius.circular(h / 2));
    canvas.drawRRect(rect, Paint()..color = Colors.white);
    canvas.drawRRect(rect.deflate(1.2), Paint()..color = m.color);
    tp.paint(canvas,
        Offset(m.at.dx - tp.width / 2, m.at.dy - tp.height / 2));
  }

  void _floorTag(Canvas canvas, _PFloor pf) {
    final tp = TextPainter(
      text: TextSpan(
          text: floorLabel(pf.floor),
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(pf.labelAt.dx - 2, pf.labelAt.dy - 10,
            tp.width + 14, 20),
        const Radius.circular(6));
    canvas.drawRRect(r, Paint()..color = AppTheme.primaryNavy);
    tp.paint(canvas, Offset(pf.labelAt.dx + 5, pf.labelAt.dy - 8));
  }

  void _pin(Canvas canvas, Offset tip) {
    const r = 9.0;
    final head = Offset(tip.dx, tip.dy - r * 1.7);
    final tail = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(head.dx - r * 0.72, head.dy + r * 0.35)
      ..lineTo(head.dx + r * 0.72, head.dy + r * 0.35)
      ..close();
    // soft shadow
    canvas.drawOval(
        Rect.fromCenter(center: tip, width: r * 1.4, height: r * 0.5),
        Paint()..color = Colors.black.withValues(alpha: 0.18));
    canvas.drawPath(tail, Paint()..color = AppTheme.danger);
    canvas.drawCircle(head, r, Paint()..color = AppTheme.danger);
    canvas.drawCircle(
        head,
        r,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawCircle(head, r * 0.38, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _FloorsPainter old) => old.proj != proj;
}

// Path helpers for terse quad building.
extension _PathQuad on Path {
  Path moveTo0(Offset o) {
    moveTo(o.dx, o.dy);
    return this;
  }

  Path line(Offset o) {
    lineTo(o.dx, o.dy);
    return this;
  }
}
