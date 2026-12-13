import 'package:campus_path_navigator/data/campus_data.dart';
import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/data/room_matcher.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/services/indoor_pathfinder.dart';
import 'package:flutter_test/flutter_test.dart';

/// Structural guards for the hand-maintained building graphs.
///
/// The node and edge blocks are pasted in from tools/indoor_graph_editor.html,
/// so nothing about them is checked at compile time: a typo'd id, a node left
/// with no edges, or a `locationId` dropped on export all analyze cleanly and
/// then fail silently at runtime — a room that can't be routed to, or a POI
/// whose "AR Indoor" button quietly disappears.
void main() {
  final graphs = indoorGraphs;

  test('there is at least one building graph', () {
    expect(graphs, isNotEmpty);
  });

  for (final entry in graphs.entries) {
    final key = entry.key;
    final g = entry.value;

    group(key, () {
      test('every edge connects two nodes that exist', () {
        final missing = <String>[];
        for (final e in g.edges) {
          if (!g.nodes.containsKey(e.fromId)) missing.add(e.fromId);
          if (!g.nodes.containsKey(e.toId)) missing.add(e.toId);
        }
        expect(missing, isEmpty,
            reason: 'edges point at ids with no node: ${missing.toSet()}');
      });

      test('node ids are unique', () {
        // BuildingGraph.build keys by id, so a duplicate silently drops one.
        expect(g.nodes.length, g.nodes.values.map((n) => n.id).toSet().length);
      });

      test('every routable node has at least one edge', () {
        // Rooms with no locationId are label-only boxes drawn on the floor
        // plan (the many `name: 'Lecture Room'` entries) — they are meant to
        // have no edges, and room_matcher skips them. Everything else is
        // either a destination or part of the corridor network, so an
        // edgeless one is a paste that lost its links.
        final stranded = g.nodes.values
            .where((n) => n.type != NodeType.room || n.locationId != null)
            .map((n) => n.id)
            .where((id) => (g.adjacency[id] ?? const []).isEmpty)
            .toList();
        expect(stranded, isEmpty,
            reason: 'unreachable — nothing links to them: $stranded');
      });

      test('every locationId points at a real campus location', () {
        final known = {for (final l in allLocations) l.id};
        final dangling = g.nodes.values
            .map((n) => n.locationId)
            .whereType<String>()
            .where((id) => !known.contains(id))
            .toSet();
        expect(dangling, isEmpty,
            reason: 'no CampusLocation with these ids: $dangling');
      });

      test('every floor is reachable from every other floor', () {
        // A floor cut off from the rest is the classic paste accident: the
        // rooms render on the plan but no route can ever reach them.
        final floors = g.nodes.values.map((n) => n.floor).toSet();
        if (floors.length < 2) return;

        final start = g.nodes.keys.first;
        final seen = <String>{start};
        final queue = <String>[start];
        while (queue.isNotEmpty) {
          for (final n in g.adjacency[queue.removeLast()] ?? const []) {
            if (seen.add(n.key)) queue.add(n.key);
          }
        }
        final reachedFloors =
            seen.map((id) => g.nodes[id]!.floor).toSet();
        expect(reachedFloors, floors,
            reason: 'floors ${floors.difference(reachedFloors)} are cut off '
                'from the component containing $start');
      });
    });
  }

  test('Block B tutorial rooms can be found and routed to', () {
    final graph = indoorGraphs['Block B']!;
    for (var number = 1; number <= 5; number++) {
      final id = 'bb_tutorial_room_$number';
      for (final query in [
        'Bilik Tutorial $number',
        'Tutorial Room $number',
        'TR$number',
      ]) {
        expect(searchLocations(query).map((location) => location.id),
            contains(id));
        expect(matchRoom(query).locationId, id);
      }
      expect(matchRoom('Bilik Tutorial $number FSKTM (30)').locationId, id);

      final destination = resolveIndoorDestination(id)!;
      expect(destination.graph, graph);
      expect(destination.node.floor, 0);
      final route = IndoorPathfinder.findRoute(
        graph,
        'bb_g_entrance',
        destination.node.id,
      );
      expect(route, isNotNull, reason: 'No route to $id');
      expect(route!.waypoints.map((node) => node.id), contains('bb_sw_entrance'));
      expect(route.segments.last.kind, EdgeKind.door);
    }
  });

  group('step-free routing', () {
    final a = indoorGraphs['Block A']!;
    final b = indoorGraphs['Block B']!;

    test('only Block B offers the "Lift only" toggle', () {
      // This getter is what gates the AR screen's toggle. Block A is
      // stairs-only, so showing the control there would guarantee failure.
      expect(b.hasAccessibleVerticalRoute, isTrue);
      expect(a.hasAccessibleVerticalRoute, isFalse);
    });

    test('every Block B floor is reachable using accessible edges only', () {
      // The generic floor-connectivity guard above walks every edge, so it
      // stays green even if the lift loses its corridor hookup and step-free
      // routing silently starts returning null. This one walks the lift.
      final floors = b.nodes.values.map((n) => n.floor).toSet();
      final start = b.nodes['bb_g_entrance']!.id;
      final seen = <String>{start};
      final queue = <String>[start];
      while (queue.isNotEmpty) {
        for (final n in b.adjacency[queue.removeLast()] ?? const []) {
          if (!n.value.isAccessible) continue;
          if (seen.add(n.key)) queue.add(n.key);
        }
      }
      final reached = seen.map((id) => b.nodes[id]!.floor).toSet();
      expect(reached, floors,
          reason: 'no step-free way to floors ${floors.difference(reached)}');
    });

    test('stairs nodes and edges agree that they are not accessible', () {
      final mismatched = b.edges
          .where((e) => e.kind == EdgeKind.stairs && e.isAccessible)
          .map((e) => '${e.fromId}->${e.toId}')
          .toList()
        ..addAll(b.nodes.values
            .where((n) => n.type == NodeType.stairs && n.isAccessible)
            .map((n) => n.id));
      expect(mismatched, isEmpty);
    });
  });

  group('Block A level 2 corridor', () {
    final a = indoorGraphs.values
        .firstWhere((g) => g.building == 'Block A');

    bool linked(String from, String to) =>
        (a.adjacency[from] ?? const []).any((e) => e.key == to);

    test('the north-south spine runs through ba_2_n51 and ba_2_n52', () {
      // These two junctions replaced the straight ba_2_n8 -> ba_2_n5 and
      // ba_2_n13 -> ba_2_n12 shortcuts, which cut through rooms.
      expect(a.nodes.containsKey('ba_2_n51'), isTrue);
      expect(a.nodes.containsKey('ba_2_n52'), isTrue);
      expect(linked('ba_2_n51', 'ba_2_n52'), isTrue);
      expect(linked('ba_2_n8', 'ba_2_n5'), isFalse);
      expect(linked('ba_2_n13', 'ba_2_n12'), isFalse);
    });

    test("Dean's Office 2 is still a routable destination", () {
      // The graph editor dropped this locationId on export once already.
      expect(a.nodes['ba_0_n15']?.locationId, 'ba_deans_office_2');
    });
  });
}
