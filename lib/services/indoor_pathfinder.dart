import 'dart:collection';
import 'dart:math';

import '../models/indoor_graph.dart';

/// One leg of a route between two consecutive waypoints.
class RouteSegment {
  final IndoorNode from;
  final IndoorNode to;
  final double distance;

  /// Plan bearing of this leg (0 deg = plan +y, clockwise). For
  /// stairs/elevator legs the bearing is meaningless; use [isVertical].
  final double bearingDeg;
  final EdgeKind kind;

  const RouteSegment({
    required this.from,
    required this.to,
    required this.distance,
    required this.bearingDeg,
    required this.kind,
  });

  bool get isVertical => kind == EdgeKind.stairs || kind == EdgeKind.elevator;
}

enum TurnDirection { straight, left, right, uTurn, stairsUp, stairsDown, elevatorUp, elevatorDown, arrive }

class TurnInstruction {
  /// Index of the waypoint at which this instruction applies.
  final int waypointIndex;
  final TurnDirection direction;
  final String text;

  const TurnInstruction({
    required this.waypointIndex,
    required this.direction,
    required this.text,
  });
}

class IndoorRoute {
  final List<IndoorNode> waypoints;
  final List<RouteSegment> segments;
  final List<TurnInstruction> instructions;
  final double totalDistance;

  const IndoorRoute({
    required this.waypoints,
    required this.segments,
    required this.instructions,
    required this.totalDistance,
  });

  IndoorNode get destination => waypoints.last;

  /// Walking ETA at 1.2 m/s.
  Duration get eta => Duration(seconds: (totalDistance / 1.2).round());

  /// Remaining distance from segment [segmentIndex], with [traveled]
  /// meters already covered along that segment.
  double remainingFrom(int segmentIndex, double traveled) {
    var d = -traveled;
    for (var i = segmentIndex; i < segments.length; i++) {
      d += segments[i].distance;
    }
    return max(0, d);
  }

  /// Floors this route passes through, in visit order (deduplicated).
  List<int> get floorsVisited {
    final floors = <int>[];
    for (final w in waypoints) {
      if (floors.isEmpty || floors.last != w.floor) floors.add(w.floor);
    }
    return floors;
  }
}

class IndoorPathfinder {
  /// A* shortest path from [startNodeId] to [goalNodeId].
  /// Returns null when unreachable (e.g. accessibleOnly with stairs-only
  /// floor transitions).
  static IndoorRoute? findRoute(
    BuildingGraph graph,
    String startNodeId,
    String goalNodeId, {
    bool accessibleOnly = false,
  }) {
    final start = graph.nodes[startNodeId];
    final goal = graph.nodes[goalNodeId];
    if (start == null || goal == null) return null;
    if (startNodeId == goalNodeId) {
      return IndoorRoute(
        waypoints: [start],
        segments: const [],
        instructions: [
          TurnInstruction(
              waypointIndex: 0,
              direction: TurnDirection.arrive,
              text: 'You have arrived at ${goal.name ?? goal.id}'),
        ],
        totalDistance: 0,
      );
    }

    double h(IndoorNode n) =>
        n.distanceTo(goal) + (n.floor - goal.floor).abs() * 10.0;

    final gScore = <String, double>{startNodeId: 0};
    final cameFrom = <String, String>{};
    final open = SplayTreeMap<double, List<String>>();
    void push(String id, double f) =>
        open.putIfAbsent(f, () => []).add(id);
    push(startNodeId, h(start));
    final closed = <String>{};

    while (open.isNotEmpty) {
      final firstKey = open.firstKey()!;
      final bucket = open[firstKey]!;
      final current = bucket.removeLast();
      if (bucket.isEmpty) open.remove(firstKey);
      if (current == goalNodeId) break;
      if (!closed.add(current)) continue;

      for (final entry in graph.adjacency[current] ?? const []) {
        final neighborId = entry.key;
        final IndoorEdge edge = entry.value;
        if (accessibleOnly && !edge.isAccessible) continue;
        if (closed.contains(neighborId)) continue;
        final tentative = gScore[current]! + edge.distance;
        if (tentative < (gScore[neighborId] ?? double.infinity)) {
          gScore[neighborId] = tentative;
          cameFrom[neighborId] = current;
          push(neighborId, tentative + h(graph.nodes[neighborId]!));
        }
      }
    }

    if (!cameFrom.containsKey(goalNodeId)) return null;

    // Reconstruct waypoints.
    final ids = <String>[goalNodeId];
    while (ids.last != startNodeId) {
      ids.add(cameFrom[ids.last]!);
    }
    final waypoints = ids.reversed.map((id) => graph.nodes[id]!).toList();

    // Build segments.
    final edgeLookup = <String, IndoorEdge>{};
    for (final e in graph.edges) {
      edgeLookup['${e.fromId}|${e.toId}'] = e;
      edgeLookup['${e.toId}|${e.fromId}'] = e;
    }
    final segments = <RouteSegment>[];
    var total = 0.0;
    for (var i = 0; i < waypoints.length - 1; i++) {
      final a = waypoints[i], b = waypoints[i + 1];
      final e = edgeLookup['${a.id}|${b.id}']!;
      segments.add(RouteSegment(
        from: a,
        to: b,
        distance: e.distance,
        bearingDeg: a.bearingTo(b),
        kind: e.kind,
      ));
      total += e.distance;
    }

    return IndoorRoute(
      waypoints: waypoints,
      segments: segments,
      instructions: _buildInstructions(waypoints, segments, goal),
      totalDistance: total,
    );
  }

  /// Signed smallest angle from bearing [a] to bearing [b], in (-180, 180].
  static double signedAngleDelta(double a, double b) {
    var d = (b - a) % 360;
    if (d > 180) d -= 360;
    if (d <= -180) d += 360;
    return d;
  }

  static List<TurnInstruction> _buildInstructions(
    List<IndoorNode> waypoints,
    List<RouteSegment> segments,
    IndoorNode goal,
  ) {
    final out = <TurnInstruction>[];
    if (segments.isEmpty) return out;

    out.add(TurnInstruction(
      waypointIndex: 0,
      direction: TurnDirection.straight,
      text: 'Head towards ${_describe(segments.first.to)}',
    ));

    for (var i = 1; i < segments.length; i++) {
      final prev = segments[i - 1];
      final next = segments[i];

      if (next.isVertical) {
        final up = next.to.floor > next.from.floor;
        final isLift = next.kind == EdgeKind.elevator;
        out.add(TurnInstruction(
          waypointIndex: i,
          direction: isLift
              ? (up ? TurnDirection.elevatorUp : TurnDirection.elevatorDown)
              : (up ? TurnDirection.stairsUp : TurnDirection.stairsDown),
          text:
              'Take the ${isLift ? 'lift' : 'stairs'} ${up ? 'up' : 'down'} to ${_floorLabel(next.to.floor)}',
        ));
        continue;
      }
      if (prev.isVertical) {
        out.add(TurnInstruction(
          waypointIndex: i,
          direction: TurnDirection.straight,
          text: 'Continue towards ${_describe(next.to)}',
        ));
        continue;
      }

      final delta = signedAngleDelta(prev.bearingDeg, next.bearingDeg);
      if (delta.abs() > 150) {
        out.add(TurnInstruction(
            waypointIndex: i,
            direction: TurnDirection.uTurn,
            text: 'Turn around'));
      } else if (delta > 30) {
        out.add(TurnInstruction(
            waypointIndex: i,
            direction: TurnDirection.right,
            text: 'Turn right'));
      } else if (delta < -30) {
        out.add(TurnInstruction(
            waypointIndex: i,
            direction: TurnDirection.left,
            text: 'Turn left'));
      } else {
        out.add(TurnInstruction(
            waypointIndex: i,
            direction: TurnDirection.straight,
            text: 'Continue straight'));
      }
    }

    out.add(TurnInstruction(
      waypointIndex: waypoints.length - 1,
      direction: TurnDirection.arrive,
      text: '${goal.name ?? 'Destination'} ${_arrivalSide(segments)}',
    ));
    return out;
  }

  static String _describe(IndoorNode n) =>
      n.name ?? (n.type == NodeType.junction ? 'the junction' : 'the corridor');

  static String _floorLabel(int floor) {
    if (floor < 0) return 'Basement ${-floor}';
    if (floor == 0) return 'the Ground floor';
    return 'Level $floor';
  }

  static String _arrivalSide(List<RouteSegment> segments) {
    if (segments.length < 2) return 'is ahead';
    final approach = segments[segments.length - 2];
    final last = segments.last;
    if (approach.isVertical || last.isVertical) return 'is ahead';
    final delta = signedAngleDelta(approach.bearingDeg, last.bearingDeg);
    if (delta > 30) return 'is on your right';
    if (delta < -30) return 'is on your left';
    return 'is straight ahead';
  }
}
