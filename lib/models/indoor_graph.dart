import 'dart:math';

/// Indoor navigation graph models.
///
/// Coordinate convention (per building, see indoor_graph_data.dart):
/// - Local frame in METERS. Origin = southwest corner of the ground-floor
///   plan. +x = rightward on the plan ("plan east"), +y = upward on the
///   plan ("plan north").
/// - `floor` uses the same int convention as CampusLocation.floor
///   (-1 basement, 0 ground, 1, 2, ...).
/// - Plan bearing: 0 deg = +y, clockwise (like a compass on the plan).
///   Convert to a real compass heading with
///   `trueBearing = planBearing + BuildingGraph.northOffsetDeg`.

enum NodeType { room, corridor, junction, stairs, elevator, entrance, qrAnchor }

enum EdgeKind { corridor, stairs, elevator, door }

class IndoorNode {
  final String id;
  final String building;
  final int floor;
  final double x;
  final double y;
  final NodeType type;

  /// Human-readable name; required for anchor nodes (entrance, stairs,
  /// qrAnchor) because they appear in the manual start picker.
  final String? name;

  /// Links to CampusLocation.id when this node is a POI destination.
  final String? locationId;

  /// Links to RoomInfo.name in floor_plan_data.dart.
  final String? roomName;

  final bool isAccessible;

  /// Optional explicit room footprint (center + size, meters, plan coords)
  /// authored in the editor. When absent, the visual room box is auto-derived
  /// (see computeRoomBox). Purely visual — routing always uses (x, y).
  final double? boxCx, boxCy, boxW, boxH;

  /// Optional free polygon footprint (flat [x1,y1,x2,y2,...] in plan meters)
  /// for rooms that aren't rectangular. Takes precedence over the rectangle.
  final List<double>? boxPts;

  const IndoorNode({
    required this.id,
    required this.building,
    required this.floor,
    required this.x,
    required this.y,
    required this.type,
    this.name,
    this.locationId,
    this.roomName,
    this.isAccessible = true,
    this.boxCx,
    this.boxCy,
    this.boxW,
    this.boxH,
    this.boxPts,
  });

  /// True when this node carries an explicit, hand-placed rectangle box.
  bool get hasBox =>
      boxW != null && boxH != null && boxCx != null && boxCy != null;

  /// True when this node carries a free polygon footprint (≥3 points).
  bool get hasPoly => boxPts != null && boxPts!.length >= 6;

  /// Places a user can plausibly say "I am here" about, i.e. the start-point
  /// picker's contents. Lifts count — Block B's is its only accessible
  /// vertical route, and standing in a lift lobby is about the least ambiguous
  /// position there is.
  bool get isAnchor =>
      type == NodeType.entrance ||
      type == NodeType.stairs ||
      type == NodeType.elevator ||
      type == NodeType.qrAnchor;

  double distanceTo(IndoorNode other) {
    final dx = other.x - x;
    final dy = other.y - y;
    return sqrt(dx * dx + dy * dy);
  }

  /// Plan bearing (deg, 0 = +y, clockwise) from this node to [other].
  double bearingTo(IndoorNode other) {
    final deg = atan2(other.x - x, other.y - y) * 180 / pi;
    return (deg + 360) % 360;
  }
}

class IndoorEdge {
  final String fromId;
  final String toId;

  /// Meters. For same-floor edges this is computed from node coordinates
  /// by [BuildingGraph.build]; for stairs/elevator it is an explicit
  /// horizontal-equivalent cost.
  final double distance;

  final EdgeKind kind;
  final bool isAccessible;

  const IndoorEdge({
    required this.fromId,
    required this.toId,
    this.distance = 0,
    this.kind = EdgeKind.corridor,
    this.isAccessible = true,
  });
}

class BuildingGraph {
  final String building;

  /// Clockwise angle (deg) from the plan +y axis to TRUE NORTH.
  /// Calibrated once on-site (stand facing plan +y, read compass).
  final double northOffsetDeg;

  /// GPS position of the local origin — used for the outdoor handoff.
  final double lat0;
  final double lng0;

  final Map<String, IndoorNode> nodes;
  final List<IndoorEdge> edges;

  /// Adjacency: nodeId -> list of (neighborId, edge).
  final Map<String, List<MapEntry<String, IndoorEdge>>> adjacency;

  BuildingGraph._({
    required this.building,
    required this.northOffsetDeg,
    required this.lat0,
    required this.lng0,
    required this.nodes,
    required this.edges,
    required this.adjacency,
  });

  /// Builds the graph, computing same-floor edge distances from node
  /// coordinates (edges with distance == 0) and the bidirectional
  /// adjacency map.
  factory BuildingGraph.build({
    required String building,
    required double northOffsetDeg,
    required double lat0,
    required double lng0,
    required List<IndoorNode> nodes,
    required List<IndoorEdge> edges,
  }) {
    final nodeMap = {for (final n in nodes) n.id: n};
    final resolved = <IndoorEdge>[];
    for (final e in edges) {
      final from = nodeMap[e.fromId];
      final to = nodeMap[e.toId];
      if (from == null || to == null) {
        assert(false,
            'Edge ${e.fromId} -> ${e.toId} references a missing node');
        continue;
      }
      final distance = e.distance > 0 ? e.distance : from.distanceTo(to);
      resolved.add(IndoorEdge(
        fromId: e.fromId,
        toId: e.toId,
        distance: distance,
        kind: e.kind,
        isAccessible: e.isAccessible,
      ));
    }

    final adjacency = <String, List<MapEntry<String, IndoorEdge>>>{};
    for (final e in resolved) {
      adjacency.putIfAbsent(e.fromId, () => []).add(MapEntry(e.toId, e));
      adjacency.putIfAbsent(e.toId, () => []).add(MapEntry(e.fromId, e));
    }

    return BuildingGraph._(
      building: building,
      northOffsetDeg: northOffsetDeg,
      lat0: lat0,
      lng0: lng0,
      nodes: nodeMap,
      edges: resolved,
      adjacency: adjacency,
    );
  }

  IndoorNode? nodeForLocation(String locationId) {
    for (final n in nodes.values) {
      if (n.locationId == locationId) return n;
    }
    return null;
  }

  IndoorNode? nodeForRoom(String roomName, int floor) {
    for (final n in nodes.values) {
      if (n.roomName == roomName && n.floor == floor) return n;
    }
    return null;
  }

  /// Anchor nodes (entrances, stairwells, QR points) for the start picker.
  List<IndoorNode> get anchors =>
      nodes.values.where((n) => n.isAnchor && n.name != null).toList()
        ..sort((a, b) {
          final f = a.floor.compareTo(b.floor);
          return f != 0 ? f : a.name!.compareTo(b.name!);
        });

  List<IndoorNode> get entrances =>
      nodes.values.where((n) => n.type == NodeType.entrance).toList();

  /// Whether this building has a step-free way between floors.
  ///
  /// Block B's lift is the only one on campus — Block A is stairs-only, so
  /// asking for an accessible route there can never succeed. The AR screen
  /// uses this to decide whether to offer the "Lift only" toggle at all,
  /// rather than showing a control that always fails.
  bool get hasAccessibleVerticalRoute =>
      edges.any((e) => e.kind == EdgeKind.elevator && e.isAccessible);

  /// Best guess for where an outdoor-to-AR handoff dropped the user: a main
  /// entrance on the lowest floor.
  ///
  /// Deterministic on purpose. The AR screen used to take `entrances.first`,
  /// i.e. whatever order the nodes happened to be declared in — and Block A
  /// has entrances on floors 0, 1 AND 2, so a reordering in the graph editor
  /// could silently start the user on the wrong floor.
  IndoorNode? get handoffEntrance {
    final list = entrances;
    if (list.isEmpty) return null;
    int mainFirst(IndoorNode n) =>
        (n.name ?? '').toLowerCase().contains('main') ? 0 : 1;
    list.sort((a, b) {
      final f = a.floor.compareTo(b.floor);
      return f != 0 ? f : mainFirst(a).compareTo(mainFirst(b));
    });
    return list.first;
  }

  /// Nearest node to a point on a given floor (any type).
  IndoorNode? nearestNode(double x, double y, int floor) {
    IndoorNode? best;
    var bestD = double.infinity;
    for (final n in nodes.values) {
      if (n.floor != floor) continue;
      final dx = n.x - x, dy = n.y - y;
      final d = dx * dx + dy * dy;
      if (d < bestD) {
        bestD = d;
        best = n;
      }
    }
    return best;
  }

  /// Sanity checks run in debug builds. Returns a list of problems
  /// (empty = healthy). Asserts in debug mode when problems exist.
  List<String> validate({List<String> requiredLocationIds = const []}) {
    final problems = <String>[];

    for (final e in edges) {
      if (!nodes.containsKey(e.fromId)) {
        problems.add('Edge references missing node ${e.fromId}');
      }
      if (!nodes.containsKey(e.toId)) {
        problems.add('Edge references missing node ${e.toId}');
      }
      final from = nodes[e.fromId], to = nodes[e.toId];
      if (from != null && to != null) {
        if (from.floor != to.floor &&
            e.kind != EdgeKind.stairs &&
            e.kind != EdgeKind.elevator) {
          problems.add(
              'Edge ${e.fromId} -> ${e.toId} crosses floors but is ${e.kind.name}');
        }
      }
    }

    // A "decorative" room is a standalone label with no navigation role:
    // type room, no locationId, no edges. These are allowed (they just show
    // "a room is here"), so they are exempt from orphan/reachability checks.
    bool isDecorative(IndoorNode n) =>
        n.type == NodeType.room &&
        n.locationId == null &&
        !(adjacency[n.id]?.isNotEmpty ?? false);

    // Orphans + connectivity.
    if (nodes.isNotEmpty) {
      for (final n in nodes.values) {
        if (!(adjacency[n.id]?.isNotEmpty ?? false) && !isDecorative(n)) {
          problems.add('Orphan node ${n.id} (no edges)');
        }
      }
      // BFS from an entrance (connected infrastructure) rather than the first
      // node, which could itself be a decorative room.
      final start =
          entrances.isNotEmpty ? entrances.first.id : nodes.keys.first;
      final visited = <String>{};
      final queue = [start];
      while (queue.isNotEmpty) {
        final id = queue.removeLast();
        if (!visited.add(id)) continue;
        for (final entry in adjacency[id] ?? const []) {
          queue.add(entry.key as String);
        }
      }
      for (final n in nodes.values) {
        if (!visited.contains(n.id) && !isDecorative(n)) {
          problems.add('Node ${n.id} unreachable from $start');
        }
      }
    }

    for (final locId in requiredLocationIds) {
      if (nodeForLocation(locId) == null) {
        problems.add('No node links to CampusLocation "$locId"');
      }
    }

    if (entrances.isEmpty) problems.add('Building has no entrance node');

    assert(problems.isEmpty,
        'Indoor graph "$building" invalid:\n${problems.join('\n')}');
    return problems;
  }
}
