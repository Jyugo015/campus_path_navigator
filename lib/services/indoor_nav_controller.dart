import 'dart:math';

import '../models/indoor_graph.dart';
import 'indoor_pathfinder.dart';
import 'indoor_positioning_service.dart';

/// Result of projecting a point onto a segment.
class EdgeProjection {
  final double x, y;

  /// Perpendicular distance from the raw point to the segment (meters).
  final double lateralDistance;

  /// Distance along the segment from its start, clamped to [0, length].
  final double along;

  const EdgeProjection({
    required this.x,
    required this.y,
    required this.lateralDistance,
    required this.along,
  });
}

/// Pure-Dart route-following logic: given a route and a stream of position
/// estimates, tracks the current segment, active instruction, remaining
/// distance, off-route state and arrival. The AR screen only renders this.
class IndoorNavController {
  final BuildingGraph graph;
  IndoorRoute route;

  /// Step-free mode: reroutes and re-anchors avoid stairs. Flip it with
  /// [setAccessibleOnly] rather than assigning directly — the current route
  /// has to be re-planned for the change to mean anything.
  bool accessibleOnly;

  static const double waypointRadius = 2.0; // m: advance to next waypoint
  static const double arrivalRadius = 3.0; // m: destination reached
  static const double offRouteDistance = 5.0; // m lateral
  static const Duration offRouteGrace = Duration(seconds: 5);

  int _segmentIndex = 0;
  double _alongSegment = 0;
  bool _arrived = false;
  DateTime? _offRouteSince;
  PositionEstimate? _lastPosition;

  IndoorNavController({
    required this.graph,
    required this.route,
    this.accessibleOnly = false,
  });

  int get segmentIndex => _segmentIndex;
  bool get arrived => _arrived;
  PositionEstimate? get lastPosition => _lastPosition;

  RouteSegment? get currentSegment =>
      _segmentIndex < route.segments.length ? route.segments[_segmentIndex] : null;

  IndoorNode get nextWaypoint => _segmentIndex < route.segments.length
      ? route.segments[_segmentIndex].to
      : route.destination;

  /// Whether the user is currently at a floor-transition point waiting to
  /// confirm they've climbed (see ARIndoorScreen stairs card).
  bool get awaitingFloorChange {
    final seg = currentSegment;
    if (seg == null || _lastPosition == null) return false;
    return seg.isVertical && _lastPosition!.floor == seg.from.floor;
  }

  double get remainingDistance =>
      _arrived ? 0 : route.remainingFrom(_segmentIndex, _alongSegment);

  Duration get remainingEta =>
      Duration(seconds: (remainingDistance / 1.2).round());

  /// The instruction to display right now: the next turn coming up.
  TurnInstruction get activeInstruction {
    if (_arrived) return route.instructions.last;
    for (final ins in route.instructions) {
      if (ins.waypointIndex > _segmentIndex) return ins;
    }
    return route.instructions.last;
  }

  /// The next instruction that asks the user to actually DO something — a
  /// turn, stairs, a lift, or arrival.
  ///
  /// A straight corridor is usually several graph nodes long (junctions where
  /// side corridors meet), and the pathfinder emits a "Continue straight"
  /// instruction at each one. Counting down to those made a single continuous
  /// 25 m walk read as "10 m", then "6 m", then "6 m" — as if the route were
  /// wrong. Manoeuvres are what the user needs the distance to.
  TurnInstruction get nextManoeuvre {
    for (final ins in route.instructions) {
      if (ins.waypointIndex > _segmentIndex &&
          ins.direction != TurnDirection.straight) {
        return ins;
      }
    }
    return route.instructions.last;
  }

  /// Distance to [nextManoeuvre], walking the route (not straight-line
  /// through walls): the hop to the next waypoint plus every whole segment
  /// between there and the manoeuvre.
  double get distanceToManoeuvre {
    final target = nextManoeuvre.waypointIndex;
    var d = distanceToNextWaypoint;
    for (var i = _segmentIndex + 1;
        i < target && i < route.segments.length;
        i++) {
      d += route.segments[i].distance;
    }
    return d;
  }

  /// Distance to the upcoming waypoint from the last known position.
  double get distanceToNextWaypoint {
    final p = _lastPosition;
    if (p == null) return currentSegment?.distance ?? 0;
    final w = nextWaypoint;
    final dx = w.x - p.x, dy = w.y - p.y;
    return sqrt(dx * dx + dy * dy);
  }

  /// Plan bearing (0 = plan +y, clockwise) from the current position to
  /// the next waypoint. Null before the first position arrives.
  double? get bearingToNextWaypoint {
    final p = _lastPosition;
    if (p == null) return null;
    final w = nextWaypoint;
    final deg = atan2(w.x - p.x, w.y - p.y) * 180 / pi;
    return (deg + 360) % 360;
  }

  /// Feeds a new position estimate. Returns true if the route was
  /// recomputed (off-route reroute) so the UI can refresh route-bound
  /// widgets (mini-map polyline, ETA baseline...).
  bool update(PositionEstimate p) {
    _lastPosition = p;
    if (_arrived) return false;

    // Arrival check first (works even when snapped badly).
    final dest = route.destination;
    if (p.floor == dest.floor) {
      final dx = dest.x - p.x, dy = dest.y - p.y;
      if (sqrt(dx * dx + dy * dy) <= arrivalRadius) {
        _arrived = true;
        _segmentIndex = route.segments.length;
        return false;
      }
    }

    // Waypoint advancement: pass every waypoint we're within radius of.
    while (_segmentIndex < route.segments.length) {
      final seg = route.segments[_segmentIndex];
      // Vertical segments only advance when the floor actually changes
      // (user confirms stairs / scans QR upstairs).
      if (seg.isVertical) {
        if (p.floor == seg.to.floor) {
          _segmentIndex++;
          _alongSegment = 0;
          continue;
        }
        break;
      }
      if (p.floor != seg.to.floor && p.floor != seg.from.floor) break;
      final dx = seg.to.x - p.x, dy = seg.to.y - p.y;
      if (sqrt(dx * dx + dy * dy) <= waypointRadius) {
        _segmentIndex++;
        _alongSegment = 0;
        continue;
      }
      break;
    }

    // Track progress + off-route on the current horizontal segment.
    final seg = currentSegment;
    if (seg != null && !seg.isVertical && p.floor == seg.from.floor) {
      final proj = projectOntoSegment(
          p.x, p.y, seg.from.x, seg.from.y, seg.to.x, seg.to.y);
      _alongSegment = proj.along;
      if (proj.lateralDistance > offRouteDistance) {
        _offRouteSince ??= DateTime.now();
        if (DateTime.now().difference(_offRouteSince!) >= offRouteGrace) {
          return _reroute(p);
        }
      } else {
        _offRouteSince = null;
      }
    } else {
      _offRouteSince = null;
    }
    return false;
  }

  /// Recomputes the route from the graph node nearest the current
  /// position. Returns true on success.
  bool _reroute(PositionEstimate p) {
    final startNode = graph.nearestNode(p.x, p.y, p.floor);
    if (startNode == null) return false;
    final newRoute = IndoorPathfinder.findRoute(
        graph, startNode.id, route.destination.id,
        accessibleOnly: accessibleOnly);
    if (newRoute == null) return false;
    route = newRoute;
    _segmentIndex = 0;
    _alongSegment = 0;
    _offRouteSince = null;
    return true;
  }

  /// Called after an external re-anchor (QR scan / manual pick):
  /// recomputes the route from that node.
  bool reanchorAt(String nodeId) {
    final newRoute = IndoorPathfinder.findRoute(
        graph, nodeId, route.destination.id,
        accessibleOnly: accessibleOnly);
    if (newRoute == null) return false;
    route = newRoute;
    _segmentIndex = 0;
    _alongSegment = 0;
    _arrived = false;
    _offRouteSince = null;
    return true;
  }

  /// Switches step-free mode and re-plans from where the user is now.
  ///
  /// Returns false and leaves every field untouched when no route exists
  /// under the new constraint, so the caller can revert its own switch and
  /// explain why instead of stranding the user with no route.
  bool setAccessibleOnly(bool value) {
    if (value == accessibleOnly) return true;

    // Same start-node choice as _reroute: nearest node to the last fix,
    // falling back to the waypoint we're currently walking from when no
    // position estimate has arrived yet.
    final p = _lastPosition;
    final start = p != null
        ? graph.nearestNode(p.x, p.y, p.floor)
        : route.waypoints[min(_segmentIndex, route.waypoints.length - 1)];
    if (start == null) return false;

    final newRoute = IndoorPathfinder.findRoute(
        graph, start.id, route.destination.id,
        accessibleOnly: value);
    if (newRoute == null) return false;

    accessibleOnly = value;
    route = newRoute;
    _segmentIndex = 0;
    _alongSegment = 0;
    _arrived = false;
    _offRouteSince = null;
    return true;
  }

  /// Projects point (px,py) onto segment (ax,ay)-(bx,by).
  static EdgeProjection projectOntoSegment(
      double px, double py, double ax, double ay, double bx, double by) {
    final abx = bx - ax, aby = by - ay;
    final len2 = abx * abx + aby * aby;
    final t = len2 == 0
        ? 0.0
        : (((px - ax) * abx + (py - ay) * aby) / len2).clamp(0.0, 1.0);
    final x = ax + t * abx, y = ay + t * aby;
    final dx = px - x, dy = py - y;
    return EdgeProjection(
      x: x,
      y: y,
      lateralDistance: sqrt(dx * dx + dy * dy),
      along: t * sqrt(len2),
    );
  }
}
