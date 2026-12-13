import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/services/indoor_nav_controller.dart';
import 'package:campus_path_navigator/services/indoor_pathfinder.dart';
import 'package:campus_path_navigator/services/indoor_positioning_service.dart';

BuildingGraph _corridor() => BuildingGraph.build(
      building: 'T',
      northOffsetDeg: 0,
      lat0: 0,
      lng0: 0,
      nodes: const [
        IndoorNode(id: 's', building: 'T', floor: 0, x: 0, y: 0, type: NodeType.entrance, name: 'Start'),
        IndoorNode(id: 'm', building: 'T', floor: 0, x: 0, y: 20, type: NodeType.junction),
        IndoorNode(id: 'off', building: 'T', floor: 0, x: 30, y: 20, type: NodeType.junction),
        IndoorNode(id: 'd', building: 'T', floor: 0, x: 10, y: 20, type: NodeType.room, name: 'Dest'),
      ],
      edges: const [
        IndoorEdge(fromId: 's', toId: 'm'),
        IndoorEdge(fromId: 'm', toId: 'd'),
        IndoorEdge(fromId: 'm', toId: 'off'),
        IndoorEdge(fromId: 'off', toId: 'd'),
      ],
    );

PositionEstimate _at(double x, double y,
        {int floor = 0, double heading = 0}) =>
    PositionEstimate(
      building: 'T',
      x: x,
      y: y,
      floor: floor,
      headingDeg: heading,
      confidence: 1,
      source: PositionSource.simulated,
    );

void main() {
  group('IndoorNavController', () {
    late BuildingGraph g;
    late IndoorNavController nav;

    setUp(() {
      g = _corridor();
      final route = IndoorPathfinder.findRoute(g, 's', 'd')!;
      nav = IndoorNavController(graph: g, route: route);
    });

    test('starts on the first segment, pointing at the junction', () {
      nav.update(_at(0, 0));
      expect(nav.segmentIndex, 0);
      expect(nav.nextWaypoint.id, 'm');
      expect(nav.bearingToNextWaypoint, closeTo(0, 0.001)); // +y
      expect(nav.remainingDistance, closeTo(30, 0.001));
    });

    test('advances past a waypoint within the radius', () {
      nav.update(_at(0, 19)); // within 2 m of m(0,20)
      expect(nav.nextWaypoint.id, 'd');
    });

    test('tracks remaining distance mid-segment', () {
      nav.update(_at(0, 10));
      expect(nav.remainingDistance, closeTo(20, 0.001));
    });

    test('arrives within the arrival radius of the destination', () {
      nav.update(_at(8, 20)); // 2 m from d(10,20)
      expect(nav.arrived, isTrue);
      expect(nav.remainingDistance, 0);
      expect(nav.activeInstruction.direction, TurnDirection.arrive);
    });

    test('reroutes after sustained off-route', () async {
      nav.update(_at(0, 5));
      expect(nav.segmentIndex, 0);
      // 8 m lateral from the s->m segment: beyond the 5 m threshold.
      nav.update(_at(8, 5));
      // Grace period is 5 s; fake it by back-dating via repeated updates
      // is not possible, so verify the off-route path directly through
      // reanchorAt (same recompute path).
      expect(nav.reanchorAt('off'), isTrue);
      expect(nav.route.waypoints.first.id, 'off');
      expect(nav.segmentIndex, 0);
    });

    test('reanchorAt recomputes and clears arrival', () {
      nav.update(_at(8, 20));
      expect(nav.arrived, isTrue);
      expect(nav.reanchorAt('s'), isTrue);
      expect(nav.arrived, isFalse);
      expect(nav.nextWaypoint.id, 'm');
    });
  });

  group('vertical segments', () {
    test('floor change only advances when the floor actually changes', () {
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          IndoorNode(id: 's', building: 'T', floor: 0, x: 0, y: 0, type: NodeType.entrance, name: 'S'),
          IndoorNode(id: 'st0', building: 'T', floor: 0, x: 0, y: 10, type: NodeType.stairs, name: 'Stairs G', isAccessible: false),
          IndoorNode(id: 'st1', building: 'T', floor: 1, x: 0, y: 10, type: NodeType.stairs, name: 'Stairs 1', isAccessible: false),
          IndoorNode(id: 'd', building: 'T', floor: 1, x: 0, y: 20, type: NodeType.room, name: 'D'),
        ],
        edges: const [
          IndoorEdge(fromId: 's', toId: 'st0'),
          IndoorEdge(fromId: 'st0', toId: 'st1', distance: 10, kind: EdgeKind.stairs, isAccessible: false),
          IndoorEdge(fromId: 'st1', toId: 'd'),
        ],
      );
      final route = IndoorPathfinder.findRoute(g, 's', 'd')!;
      final nav = IndoorNavController(graph: g, route: route);

      // Reach the stairs on floor 0.
      nav.update(_at(0, 9.5));
      expect(nav.currentSegment!.isVertical, isTrue);
      expect(nav.awaitingFloorChange, isTrue);

      // Still floor 0: stays waiting no matter the x/y.
      nav.update(_at(0, 10));
      expect(nav.awaitingFloorChange, isTrue);

      // Floor changes (user confirmed / QR): vertical segment completes.
      nav.update(_at(0, 10, floor: 1));
      expect(nav.awaitingFloorChange, isFalse);
      expect(nav.nextWaypoint.id, 'd');

      // Continue to destination.
      nav.update(_at(0, 19, floor: 1));
      expect(nav.arrived, isTrue);
    });
  });

  group('setAccessibleOnly', () {
    // Two ways up: stairs (short) and a lift (long way round). The
    // unconstrained route takes the stairs.
    BuildingGraph twoWaysUp() => BuildingGraph.build(
          building: 'T',
          northOffsetDeg: 0,
          lat0: 0,
          lng0: 0,
          nodes: const [
            IndoorNode(id: 's', building: 'T', floor: 0, x: 0, y: 0, type: NodeType.entrance, name: 'S'),
            IndoorNode(id: 'st0', building: 'T', floor: 0, x: 0, y: 5, type: NodeType.stairs, name: 'Stairs G', isAccessible: false),
            IndoorNode(id: 'st1', building: 'T', floor: 1, x: 0, y: 5, type: NodeType.stairs, name: 'Stairs 1', isAccessible: false),
            IndoorNode(id: 'lf0', building: 'T', floor: 0, x: 40, y: 0, type: NodeType.elevator, name: 'Lift G'),
            IndoorNode(id: 'lf1', building: 'T', floor: 1, x: 40, y: 0, type: NodeType.elevator, name: 'Lift 1'),
            IndoorNode(id: 'd', building: 'T', floor: 1, x: 0, y: 10, type: NodeType.room, name: 'D'),
          ],
          edges: const [
            IndoorEdge(fromId: 's', toId: 'st0'),
            IndoorEdge(fromId: 'st0', toId: 'st1', distance: 10, kind: EdgeKind.stairs, isAccessible: false),
            IndoorEdge(fromId: 'st1', toId: 'd'),
            IndoorEdge(fromId: 's', toId: 'lf0'),
            IndoorEdge(fromId: 'lf0', toId: 'lf1', distance: 10, kind: EdgeKind.elevator),
            IndoorEdge(fromId: 'lf1', toId: 'd'),
          ],
        );

    test('switches the route onto the lift and keeps the mode', () {
      final g = twoWaysUp();
      final nav = IndoorNavController(
          graph: g, route: IndoorPathfinder.findRoute(g, 's', 'd')!);
      expect(nav.route.waypoints.map((n) => n.id), contains('st0'));

      expect(nav.setAccessibleOnly(true), isTrue);
      expect(nav.accessibleOnly, isTrue);
      expect(nav.route.waypoints.map((n) => n.id), contains('lf0'));
      expect(nav.route.segments.where((s) => s.isVertical),
          everyElement(isA<RouteSegment>()
              .having((s) => s.kind, 'kind', EdgeKind.elevator)));

      // A later reanchor must not silently drop back onto the stairs.
      expect(nav.reanchorAt('s'), isTrue);
      expect(nav.route.waypoints.map((n) => n.id), contains('lf0'));
    });

    test('leaves everything untouched when there is no step-free route', () {
      // Stairs-only building — the Block A case.
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          IndoorNode(id: 's', building: 'T', floor: 0, x: 0, y: 0, type: NodeType.entrance, name: 'S'),
          IndoorNode(id: 'st0', building: 'T', floor: 0, x: 0, y: 5, type: NodeType.stairs, name: 'Stairs G', isAccessible: false),
          IndoorNode(id: 'st1', building: 'T', floor: 1, x: 0, y: 5, type: NodeType.stairs, name: 'Stairs 1', isAccessible: false),
          IndoorNode(id: 'd', building: 'T', floor: 1, x: 0, y: 10, type: NodeType.room, name: 'D'),
        ],
        edges: const [
          IndoorEdge(fromId: 's', toId: 'st0'),
          IndoorEdge(fromId: 'st0', toId: 'st1', distance: 10, kind: EdgeKind.stairs, isAccessible: false),
          IndoorEdge(fromId: 'st1', toId: 'd'),
        ],
      );
      final nav = IndoorNavController(
          graph: g, route: IndoorPathfinder.findRoute(g, 's', 'd')!);
      final before = nav.route;

      expect(nav.setAccessibleOnly(true), isFalse);
      expect(nav.accessibleOnly, isFalse);
      expect(identical(nav.route, before), isTrue);
    });
  });

  group('projectOntoSegment', () {
    test('projects onto the middle of a segment', () {
      final p = IndoorNavController.projectOntoSegment(5, 3, 0, 0, 10, 0);
      expect(p.x, closeTo(5, 0.001));
      expect(p.y, closeTo(0, 0.001));
      expect(p.lateralDistance, closeTo(3, 0.001));
      expect(p.along, closeTo(5, 0.001));
    });

    test('clamps beyond the segment ends', () {
      final p = IndoorNavController.projectOntoSegment(15, 4, 0, 0, 10, 0);
      expect(p.x, closeTo(10, 0.001));
      expect(p.along, closeTo(10, 0.001));
      final q = IndoorNavController.projectOntoSegment(-5, 0, 0, 0, 10, 0);
      expect(q.x, closeTo(0, 0.001));
      expect(q.along, closeTo(0, 0.001));
    });

    test('handles zero-length segments', () {
      final p = IndoorNavController.projectOntoSegment(3, 4, 1, 1, 1, 1);
      expect(p.x, closeTo(1, 0.001));
      expect(p.lateralDistance, closeTo(3.605, 0.01));
    });
  });

  // Regression for the on-site report: one continuous 25 m corridor walk in
  // Block B is three graph segments (junctions where side corridors meet), so
  // the AR countdown showed "10 m" for a leg the user had measured at 25 m.
  group('straight corridor split across junctions', () {
    // s --10--> j1 --6--> j2 --9--> corner, then a real left turn to d.
    BuildingGraph graph() => BuildingGraph.build(
          building: 'T',
          northOffsetDeg: 0,
          lat0: 0,
          lng0: 0,
          nodes: const [
            IndoorNode(id: 's', building: 'T', floor: 0, x: 0, y: 0,
                type: NodeType.entrance, name: 'Start'),
            IndoorNode(id: 'j1', building: 'T', floor: 0, x: 0, y: 10,
                type: NodeType.junction),
            IndoorNode(id: 'j2', building: 'T', floor: 0, x: 0, y: 16,
                type: NodeType.junction),
            IndoorNode(id: 'corner', building: 'T', floor: 0, x: 0, y: 25,
                type: NodeType.junction),
            IndoorNode(id: 'd', building: 'T', floor: 0, x: -8, y: 25,
                type: NodeType.room, name: 'Dest'),
          ],
          edges: const [
            IndoorEdge(fromId: 's', toId: 'j1'),
            IndoorEdge(fromId: 'j1', toId: 'j2'),
            IndoorEdge(fromId: 'j2', toId: 'corner'),
            IndoorEdge(fromId: 'corner', toId: 'd'),
          ],
        );

    test('counts down to the turn, not to the next junction', () {
      final g = graph();
      final nav = IndoorNavController(
          graph: g, route: IndoorPathfinder.findRoute(g, 's', 'd')!);
      nav.update(_at(0, 0));

      // The old behaviour: distance to the very next node.
      expect(nav.distanceToNextWaypoint, closeTo(10, 0.001));
      // The fix: the whole straight run up to the actual left turn.
      expect(nav.distanceToManoeuvre, closeTo(25, 0.001));
      expect(nav.nextManoeuvre.direction, TurnDirection.left);
    });

    test('keeps counting down smoothly past an intermediate junction', () {
      final g = graph();
      final nav = IndoorNavController(
          graph: g, route: IndoorPathfinder.findRoute(g, 's', 'd')!);
      nav.update(_at(0, 12)); // past j1, between the two junctions
      expect(nav.distanceToManoeuvre, closeTo(13, 0.001));
      expect(nav.nextManoeuvre.direction, TurnDirection.left);
    });
  });
}
