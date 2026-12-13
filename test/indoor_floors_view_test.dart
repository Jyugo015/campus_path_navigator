import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/widgets/indoor_floors_view.dart';
import 'package:campus_path_navigator/widgets/indoor_map_geometry.dart';

void main() {
  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  group('room box', () {
    test('uses the explicit hand-placed box when present', () {
      const room = IndoorNode(
        id: 'r',
        building: 'T',
        floor: 0,
        x: 0,
        y: 0,
        type: NodeType.room,
        name: 'Room',
        boxCx: 12,
        boxCy: 8,
        boxW: 6,
        boxH: 4,
      );
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          room,
          IndoorNode(id: 'c', building: 'T', floor: 0, x: 0, y: -3,
              type: NodeType.corridor),
          IndoorNode(id: 'e', building: 'T', floor: 0, x: 0, y: -6,
              type: NodeType.entrance, name: 'E'),
        ],
        edges: const [
          IndoorEdge(fromId: 'r', toId: 'c', kind: EdgeKind.door),
          IndoorEdge(fromId: 'c', toId: 'e'),
        ],
      );
      final box = computeRoomBox(g, g.nodes['r']!);
      expect(box.corners.length, 4);
      expect(box.center.dx, closeTo(12, 0.001));
      expect(box.center.dy, closeTo(8, 0.001));
    });

    test('uses a free polygon (boxPts) when present', () {
      const room = IndoorNode(
        id: 'r',
        building: 'T',
        floor: 0,
        x: 0,
        y: 0,
        type: NodeType.room,
        name: 'Wedge',
        boxPts: [0, 0, 10, 2, 8, 9, 1, 6], // a non-rectangular quad
      );
      final g = BuildingGraph.build(
        building: 'T',
        northOffsetDeg: 0,
        lat0: 0,
        lng0: 0,
        nodes: const [
          room,
          IndoorNode(id: 'e', building: 'T', floor: 0, x: 0, y: -6,
              type: NodeType.entrance, name: 'E'),
        ],
        edges: const [IndoorEdge(fromId: 'r', toId: 'e', kind: EdgeKind.door)],
      );
      final box = computeRoomBox(g, g.nodes['r']!);
      expect(box.corners.length, 4);
      expect(box.corners[1], const Offset(10, 2));
    });

    test('falls back to auto-derivation without an explicit box', () {
      final dest = blockBGraph.nodeForLocation('lecture_hall_1')!;
      final box = computeRoomBox(blockBGraph, dest);
      expect(box.corners.length, 4); // auto rectangle
    });
  });

  testWidgets('Block B: renders stacked overview and drills into a floor',
      (tester) async {
    await tester.pumpWidget(host(IndoorFloorsView(
      graph: blockBGraph,
      destination: blockBGraph.nodeForLocation('lecture_hall_1'),
    )));
    await tester.pump();
    expect(find.byType(IndoorFloorsView), findsOneWidget);
    expect(tester.takeException(), isNull); // paint of the iso overview

    // Tap the "G" floor chip → flat single-floor plan.
    await tester.tap(find.text('G').first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(tester.takeException(), isNull); // paint of the flat floor

    // Back to overview.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Block A: renders without error, incl. multi-floor destination',
      (tester) async {
    await tester.pumpWidget(host(IndoorFloorsView(
      graph: blockAGraph,
      destination: blockAGraph.nodeForLocation('micro_lab_1'), // Level 1
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('L1').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders with no destination (whole-building view)',
      (tester) async {
    await tester.pumpWidget(host(IndoorFloorsView(graph: blockBGraph)));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
