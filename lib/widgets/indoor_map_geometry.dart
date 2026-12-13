import 'dart:math';

import 'package:flutter/material.dart';

import '../models/indoor_graph.dart';

/// A room footprint as a polygon of plan (building-local, meter) points.
/// A rectangle is just its 4 corners, so both the 2D minimap and the stacked
/// floors view can render every room the same way (rect or free quad).
class RoomBox {
  final IndoorNode node;
  final List<Offset> corners; // plan coords (meters), in order
  const RoomBox({required this.node, required this.corners});

  /// Centroid, for label / pin placement.
  Offset get center {
    var x = 0.0, y = 0.0;
    for (final c in corners) {
      x += c.dx;
      y += c.dy;
    }
    return Offset(x / corners.length, y / corners.length);
  }
}

List<Offset> _rectCorners(double cx, double cy, double w, double h) => [
      Offset(cx - w / 2, cy - h / 2),
      Offset(cx + w / 2, cy - h / 2),
      Offset(cx + w / 2, cy + h / 2),
      Offset(cx - w / 2, cy + h / 2),
    ];

/// Circulation nodes worth marking on a floor plan: how to badge them.
/// Returns null for node types that are not places (corridor, junction) or
/// that are an internal positioning detail (qrAnchor).
///
/// Colours match the node palette in tools/indoor_graph_editor.html, so the
/// editor and the app read the same way.
({String code, Color color})? circulationMarker(IndoorNode node) {
  switch (node.type) {
    case NodeType.stairs:
      return (code: 'S', color: const Color(0xFFFF9F43));
    case NodeType.elevator:
      return (code: 'L', color: const Color(0xFF26DE81));
    case NodeType.entrance:
      return (code: 'IN', color: const Color(0xFFEE5253));
    case NodeType.room:
    case NodeType.corridor:
    case NodeType.junction:
    case NodeType.qrAnchor:
      return null;
  }
}

/// Default room footprint (meters) by name keyword — schematic, not survey.
(double, double) roomSizeFor(String name) {
  final n = name.toLowerCase();
  if (n.contains('theater') || n.contains('theatre') || n.contains('dewan')) {
    return (9, 6);
  }
  if (n.contains('lecture') || n.contains('seminar')) return (6.5, 5);
  if (n.contains('lab') || n.contains('makmal')) return (6, 5);
  if (n.contains('office') || n.contains('pejabat') || n.contains('admin')) {
    return (6, 4.5);
  }
  if (n.contains('toilet') ||
      n.contains('tandas') ||
      n.contains('store') ||
      n.contains('stor') ||
      n.contains('surau')) {
    return (3.5, 3);
  }
  return (5, 4);
}

/// Room rectangle for drawing. Uses the node's explicit hand-placed box
/// when present (authored in the editor); otherwise auto-derives one by
/// pushing away from the room's corridor neighbour, sized by room type.
RoomBox computeRoomBox(BuildingGraph graph, IndoorNode room) {
  if (room.hasPoly) {
    final pts = <Offset>[];
    final b = room.boxPts!;
    for (var i = 0; i + 1 < b.length; i += 2) {
      pts.add(Offset(b[i], b[i + 1]));
    }
    return RoomBox(node: room, corners: pts);
  }
  if (room.hasBox) {
    return RoomBox(
      node: room,
      corners: _rectCorners(room.boxCx!, room.boxCy!, room.boxW!, room.boxH!),
    );
  }
  IndoorNode? corridor;
  for (final entry in graph.adjacency[room.id] ?? const []) {
    final n = graph.nodes[entry.key];
    if (n != null &&
        (n.type == NodeType.corridor ||
            n.type == NodeType.junction ||
            n.type == NodeType.entrance)) {
      corridor = n;
      break;
    }
  }
  final size = roomSizeFor(room.name ?? room.roomName ?? '');
  var dx = 0.0, dy = 1.0;
  if (corridor != null) {
    dx = room.x - corridor.x;
    dy = room.y - corridor.y;
    final len = sqrt(dx * dx + dy * dy);
    if (len > 0.01) {
      dx /= len;
      dy /= len;
    } else {
      dx = 0;
      dy = 1;
    }
  }
  final off = max(size.$1, size.$2) / 2;
  return RoomBox(
    node: room,
    corners: _rectCorners(room.x + dx * off, room.y + dy * off, size.$1, size.$2),
  );
}
