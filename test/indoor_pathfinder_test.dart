import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/services/indoor_pathfinder.dart';

/// Small fixture: two floors, a corridor of 3 nodes per floor, one
/// stairwell (not accessible) and one lift, one room per floor.
///
///   g:  a --10-- b --10-- c        1:  a1 --10-- b1 --10-- c1
///       |        |        |            |                   |
///     stairs   room_g   lift        stairs               lift
///                                       |
///                                     room_1 (door off a1)
BuildingGraph _fixture({bool withLift = true}) {
  return BuildingGraph.build(
    building: 'Test',
    northOffsetDeg: 0,
    lat0: 0,
    lng0: 0,
    nodes: const [
      IndoorNode(id: 'a', building: 'Test', floor: 0, x: 0, y: 0, type: NodeType.junction),
      IndoorNode(id: 'b', building: 'Test', floor: 0, x: 10, y: 0, type: NodeType.junction),
      IndoorNode(id: 'c', building: 'Test', floor: 0, x: 20, y: 0, type: NodeType.junction),
      IndoorNode(id: 'entrance', building: 'Test', floor: 0, x: 0, y: -5, type: NodeType.entrance, name: 'Main Entrance'),
      IndoorNode(id: 'room_g', building: 'Test', floor: 0, x: 10, y: 5, type: NodeType.room, name: 'Room G', locationId: 'loc_g'),
      IndoorNode(id: 'stairs_g', building: 'Test', floor: 0, x: -3, y: 0, type: NodeType.stairs, name: 'Stairs G', isAccessible: false),
      IndoorNode(id: 'lift_g', building: 'Test', floor: 0, x: 23, y: 0, type: NodeType.elevator, name: 'Lift G'),
      IndoorNode(id: 'a1', building: 'Test', floor: 1, x: 0, y: 0, type: NodeType.junction),
      IndoorNode(id: 'b1', building: 'Test', floor: 1, x: 10, y: 0, type: NodeType.junction),
      IndoorNode(id: 'c1', building: 'Test', floor: 1, x: 20, y: 0, type: NodeType.junction),
      IndoorNode(id: 'room_1', building: 'Test', floor: 1, x: 0, y: 5, type: NodeType.room, name: 'Room 1', locationId: 'loc_1'),
      IndoorNode(id: 'stairs_1', building: 'Test', floor: 1, x: -3, y: 0, type: NodeType.stairs, name: 'Stairs 1', isAccessible: false),
      IndoorNode(id: 'lift_1', building: 'Test', floor: 1, x: 23, y: 0, type: NodeType.elevator, name: 'Lift 1'),
    ],
    edges: [
      const IndoorEdge(fromId: 'entrance', toId: 'a'),
      const IndoorEdge(fromId: 'a', toId: 'b'),
      const IndoorEdge(fromId: 'b', toId: 'c'),
      const IndoorEdge(fromId: 'b', toId: 'room_g', kind: EdgeKind.door),
      const IndoorEdge(fromId: 'a', toId: 'stairs_g'),
      const IndoorEdge(fromId: 'c', toId: 'lift_g'),
      const IndoorEdge(fromId: 'a1', toId: 'b1'),
      const IndoorEdge(fromId: 'b1', toId: 'c1'),
      const IndoorEdge(fromId: 'a1', toId: 'room_1', kind: EdgeKind.door),
      const IndoorEdge(fromId: 'a1', toId: 'stairs_1'),
      const IndoorEdge(fromId: 'c1', toId: 'lift_1'),
      const IndoorEdge(
          fromId: 'stairs_g', toId: 'stairs_1', distance: 10,
          kind: EdgeKind.stairs, isAccessible: false),
      if (withLift)
        const IndoorEdge(
            fromId: 'lift_g', toId: 'lift_1', distance: 10,
            kind: EdgeKind.elevator),
    ],
  );
}

void main() {
  group('A* pathfinding', () {
    test('finds the shortest same-floor path', () {
      final g = _fixture();
      final route = IndoorPathfinder.findRoute(g, 'entrance', 'room_g');
      expect(route, isNotNull);
      expect(route!.waypoints.map((n) => n.id).toList(),
          ['entrance', 'a', 'b', 'room_g']);
      expect(route.totalDistance, closeTo(5 + 10 + 5, 0.001));
    });

    test('multi-floor route prefers the stairs when shorter', () {
      final g = _fixture();
      final route = IndoorPathfinder.findRoute(g, 'entrance', 'room_1');
      expect(route, isNotNull);
      // Via stairs: entrance-a(5) a-stairs_g(3) climb(10) stairs_1-a1(3)
      // a1-room_1(5) = 26. Via lift would be 5+10+10+3+10+3+10+5 = much more.
      expect(route!.waypoints.map((n) => n.id).toList(),
          ['entrance', 'a', 'stairs_g', 'stairs_1', 'a1', 'room_1']);
    });

    test('accessibleOnly avoids stairs and takes the lift', () {
      final g = _fixture();
      final route = IndoorPathfinder.findRoute(g, 'entrance', 'room_1',
          accessibleOnly: true);
      expect(route, isNotNull);
      final ids = route!.waypoints.map((n) => n.id).toList();
      expect(ids.contains('stairs_g'), isFalse);
      expect(ids.contains('lift_g'), isTrue);
      expect(ids.contains('lift_1'), isTrue);
    });

    test('accessibleOnly returns null when only stairs connect floors', () {
      final g = _fixture(withLift: false);
      final route = IndoorPathfinder.findRoute(g, 'entrance', 'room_1',
          accessibleOnly: true);
      expect(route, isNull);
    });

    test('start == goal produces an arrive-only route', () {
      final g = _fixture();
      final route = IndoorPathfinder.findRoute(g, 'room_g', 'room_g');
      expect(route, isNotNull);
      expect(route!.totalDistance, 0);
      expect(route.instructions.single.direction, TurnDirection.arrive);
    });

    test('unknown node ids return null', () {
      final g = _fixture();
      expect(IndoorPathfinder.findRoute(g, 'nope', 'room_g'), isNull);
    });
  });

  group('turn instructions', () {
    test('multi-floor route includes a stairs instruction', () {
      final g = _fixture();
      final route = IndoorPathfinder.findRoute(g, 'entrance', 'room_1')!;
      expect(
          route.instructions
              .any((i) => i.direction == TurnDirection.stairsUp),
          isTrue);
      expect(route.instructions.last.direction, TurnDirection.arrive);
    });

    test('left/right sign convention', () {
      // Walking +y then turning to +x is a RIGHT turn (clockwise).
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          IndoorNode(id: 's', building: 'T', floor: 0, x: 0, y: 0, type: NodeType.entrance, name: 'S'),
          IndoorNode(id: 'm', building: 'T', floor: 0, x: 0, y: 10, type: NodeType.junction),
          IndoorNode(id: 'r', building: 'T', floor: 0, x: 10, y: 10, type: NodeType.room, name: 'R'),
        ],
        edges: const [
          IndoorEdge(fromId: 's', toId: 'm'),
          IndoorEdge(fromId: 'm', toId: 'r'),
        ],
      );
      final route = IndoorPathfinder.findRoute(g, 's', 'r')!;
      expect(
          route.instructions
              .any((i) => i.direction == TurnDirection.right),
          isTrue);
    });
  });

  group('bearing math', () {
    const n = IndoorNode(
        id: 'o', building: 'T', floor: 0, x: 0, y: 0, type: NodeType.corridor);
    test('bearings across all quadrants', () {
      expect(
          n.bearingTo(const IndoorNode(id: 'a', building: 'T', floor: 0, x: 0, y: 1, type: NodeType.corridor)),
          closeTo(0, 0.001)); // +y = plan north
      expect(
          n.bearingTo(const IndoorNode(id: 'b', building: 'T', floor: 0, x: 1, y: 0, type: NodeType.corridor)),
          closeTo(90, 0.001)); // +x = plan east
      expect(
          n.bearingTo(const IndoorNode(id: 'c', building: 'T', floor: 0, x: 0, y: -1, type: NodeType.corridor)),
          closeTo(180, 0.001));
      expect(
          n.bearingTo(const IndoorNode(id: 'd', building: 'T', floor: 0, x: -1, y: 0, type: NodeType.corridor)),
          closeTo(270, 0.001));
    });

    test('signed angle delta wraps at +-180', () {
      expect(IndoorPathfinder.signedAngleDelta(350, 10), closeTo(20, 0.001));
      expect(IndoorPathfinder.signedAngleDelta(10, 350), closeTo(-20, 0.001));
      expect(IndoorPathfinder.signedAngleDelta(0, 180), closeTo(180, 0.001));
      expect(IndoorPathfinder.signedAngleDelta(90, 90), closeTo(0, 0.001));
    });
  });

  group('validation', () {
    test('a decorative room (no edges, no locationId) is allowed', () {
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          IndoorNode(id: 'e', building: 'T', floor: 0, x: 0, y: 0,
              type: NodeType.entrance, name: 'E'),
          IndoorNode(id: 'r', building: 'T', floor: 0, x: 5, y: 0,
              type: NodeType.room, name: 'Navigable Room'),
          // Standalone decorative room: no edges, no locationId.
          IndoorNode(id: 'deco', building: 'T', floor: 0, x: 20, y: 20,
              type: NodeType.room, name: 'Storage (display only)'),
        ],
        edges: const [IndoorEdge(fromId: 'e', toId: 'r', kind: EdgeKind.door)],
      );
      expect(g.validate(), isEmpty);
    });

    test('an orphan corridor is still flagged', () {
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          IndoorNode(id: 'e', building: 'T', floor: 0, x: 0, y: 0,
              type: NodeType.entrance, name: 'E'),
          IndoorNode(id: 'r', building: 'T', floor: 0, x: 5, y: 0,
              type: NodeType.room, name: 'R'),
          IndoorNode(id: 'lonely', building: 'T', floor: 0, x: 30, y: 30,
              type: NodeType.corridor),
        ],
        edges: const [IndoorEdge(fromId: 'e', toId: 'r', kind: EdgeKind.door)],
      );
      // validate() asserts on problems in debug/test mode.
      expect(() => g.validate(),
          throwsA(predicate((e) => e.toString().contains('lonely'))));
    });
  });

  // The AR handoff has to guess which door the user came in by. It used to
  // take entrances.first — declaration order — and Block A has entrances on
  // floors 0, 1 AND 2, so a reorder in the graph editor could silently start
  // the user on the wrong floor.
  group('handoff entrance', () {
    test('is a ground-floor main entrance in both real buildings', () {
      final a = blockAGraph.handoffEntrance!;
      expect(a.floor, 0);
      expect(a.name, 'Block A Main Entrance (Left)');

      final b = blockBGraph.handoffEntrance!;
      expect(b.floor, 0);
      expect(b.name, 'Block B Main Entrance');
    });

    test('prefers the lowest floor and "main" over declaration order', () {
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          // Upper-floor door declared FIRST, on purpose.
          IndoorNode(id: 'up', building: 'T', floor: 2, x: 0, y: 0,
              type: NodeType.entrance, name: 'Main Entrance Level 2'),
          IndoorNode(id: 'side', building: 'T', floor: 0, x: 5, y: 0,
              type: NodeType.entrance, name: 'Side Door'),
          IndoorNode(id: 'main', building: 'T', floor: 0, x: 10, y: 0,
              type: NodeType.entrance, name: 'Main Entrance'),
        ],
        edges: const [
          IndoorEdge(fromId: 'up', toId: 'side'),
          IndoorEdge(fromId: 'side', toId: 'main'),
        ],
      );
      expect(g.handoffEntrance!.id, 'main');
    });

    test('returns null when a building has no entrance', () {
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          IndoorNode(id: 'a', building: 'T', floor: 0, x: 0, y: 0,
              type: NodeType.corridor),
          IndoorNode(id: 'b', building: 'T', floor: 0, x: 5, y: 0,
              type: NodeType.corridor),
        ],
        edges: const [IndoorEdge(fromId: 'a', toId: 'b')],
      );
      expect(g.handoffEntrance, isNull);
    });
  });

  group('real Block A graph', () {
    test('validates with no problems', () {
      final problems = blockAGraph.validate(
          requiredLocationIds: ['admin_office', 'micro_lab_1']);
      expect(problems, isEmpty);
    });

    test('routes from main entrance to the Admin Office (Ground)', () {
      final start = blockAGraph.entrances.first;
      final dest = blockAGraph.nodeForLocation('admin_office');
      expect(dest, isNotNull);
      final route =
          IndoorPathfinder.findRoute(blockAGraph, start.id, dest!.id);
      expect(route, isNotNull);
      expect(route!.floorsVisited, [0]);
    });

    test('routes multi-floor to Micro Lab 1 (Level 1)', () {
      final start = blockAGraph.entrances.first;
      final dest = blockAGraph.nodeForLocation('micro_lab_1');
      expect(dest, isNotNull);
      final route =
          IndoorPathfinder.findRoute(blockAGraph, start.id, dest!.id);
      expect(route, isNotNull);
      expect(route!.floorsVisited, [0, 1]);
    });

    test('accessible route upstairs is impossible (no lift in Block A)',
        () {
      final start = blockAGraph.entrances.first;
      final dest = blockAGraph.nodeForLocation('micro_lab_1')!;
      final route = IndoorPathfinder.findRoute(
          blockAGraph, start.id, dest.id,
          accessibleOnly: true);
      expect(route, isNull);
    });
  });

  group('real Block B graph', () {
    test('validates with no problems', () {
      final problems =
          blockBGraph.validate(requiredLocationIds: ['lecture_hall_1']);
      expect(problems, isEmpty);
    });

    test('routes from main entrance to Lecture Theater 1', () {
      final start = blockBGraph.entrances.first;
      final dest = blockBGraph.nodeForLocation('lecture_hall_1');
      expect(dest, isNotNull);
      final route =
          IndoorPathfinder.findRoute(blockBGraph, start.id, dest!.id);
      expect(route, isNotNull);
      expect(route!.totalDistance, greaterThan(0));
    });

    test('routes multi-floor to Micro Lab 7 (Level 1)', () {
      final start = blockBGraph.entrances.first;
      final dest = blockBGraph.nodeForRoom('Micro Lab 7', 1);
      expect(dest, isNotNull);
      final route =
          IndoorPathfinder.findRoute(blockBGraph, start.id, dest!.id);
      expect(route, isNotNull);
      expect(route!.floorsVisited, [0, 1]);
    });

    test('accessible route to Level 1 uses the lift', () {
      final start = blockBGraph.entrances.first;
      final dest = blockBGraph.nodeForRoom('Micro Lab 7', 1)!;
      final route = IndoorPathfinder.findRoute(
          blockBGraph, start.id, dest.id,
          accessibleOnly: true);
      expect(route, isNotNull);
      expect(
          route!.waypoints.any((n) => n.type == NodeType.elevator), isTrue);
      expect(
          route.waypoints.any((n) => n.type == NodeType.stairs), isFalse);
    });

    test('accessible route to Level 2 reaches Stroustrup Lab via the lift',
        () {
      final start = blockBGraph.entrances.first;
      final dest = blockBGraph.nodeForRoom('Stroustrup Lab 1', 2)!;
      final route = IndoorPathfinder.findRoute(
          blockBGraph, start.id, dest.id,
          accessibleOnly: true);
      expect(route, isNotNull, reason: 'lift must reach Level 2');
      expect(route!.floorsVisited, [0, 1, 2]);
      expect(route.waypoints.any((n) => n.type == NodeType.stairs), isFalse);
    });
  });
}
