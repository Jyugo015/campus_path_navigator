import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/screens/ar_screen.dart';
import 'package:campus_path_navigator/services/indoor_nav_controller.dart';
import 'package:campus_path_navigator/services/indoor_pathfinder.dart';
import 'package:campus_path_navigator/services/indoor_positioning_service.dart';

/// The route that exposed the bug on site: Block A West Entrance to the
/// Discussion Room is one 33 m straight run (three graph segments) followed
/// by a single left turn — so the badge said "TURN LEFT" for the whole walk.
void main() {
  group('arManoeuvreLabels', () {
    test('a distant turn does not become the headline', () {
      final l = arManoeuvreLabels(
        manoeuvreText: 'Turn left',
        manoeuvreDirection: TurnDirection.left,
        distanceToManoeuvre: 33.5,
        relativeBearingDeg: 0,
      );
      expect(l.headline, 'CONTINUE STRAIGHT');
      expect(l.sub, 'then turn left in 34 m');
    });

    test('the turn takes over once the user is at the junction', () {
      final l = arManoeuvreLabels(
        manoeuvreText: 'Turn left',
        manoeuvreDirection: TurnDirection.left,
        distanceToManoeuvre: 4,
        relativeBearingDeg: 0,
      );
      expect(l.headline, 'TURN LEFT');
      expect(l.sub, '4 m');
    });

    test('an arrival may lead early — it is not a manoeuvre to brace for', () {
      final l = arManoeuvreLabels(
        manoeuvreText: 'Discussion Room is straight ahead',
        manoeuvreDirection: TurnDirection.arrive,
        distanceToManoeuvre: 11,
        relativeBearingDeg: 0,
      );
      expect(l.headline, 'DISCUSSION ROOM IS STRAIGHT AHEAD');
      expect(l.sub, '11 m');
    });

    test('facing the wrong way overrides everything', () {
      final l = arManoeuvreLabels(
        manoeuvreText: 'Turn left',
        manoeuvreDirection: TurnDirection.left,
        distanceToManoeuvre: 33,
        relativeBearingDeg: 170,
      );
      expect(l.headline, 'TURN AROUND');
    });
  });

  group('on the real West Entrance -> Discussion Room route', () {
    late IndoorNavController nav;
    late IndoorRoute route;

    setUp(() {
      final graph = indoorGraphs['Block A']!;
      route = IndoorPathfinder.findRoute(graph, 'ba_1_w_entrance', 'ba_1_discussion')!;
      nav = IndoorNavController(graph: graph, route: route);
    });

    test('the route really is straight-then-left', () {
      expect(route.instructions.first.direction, TurnDirection.straight);
      expect(route.instructions.any((i) => i.direction == TurnDirection.left),
          isTrue);
    });

    test('never says TURN LEFT while the turn is more than 6 m away', () {
      // Step the estimate through every waypoint and check the headline the
      // screen would render at each one.
      for (final w in route.waypoints) {
        nav.update(PositionEstimate(
          building: w.building,
          x: w.x,
          y: w.y,
          floor: w.floor,
          headingDeg: 0,
          confidence: 1,
          source: PositionSource.manual,
        ));
        final m = nav.nextManoeuvre;
        final d = nav.distanceToManoeuvre;
        final l = arManoeuvreLabels(
          manoeuvreText: m.text,
          manoeuvreDirection: m.direction,
          distanceToManoeuvre: d,
          relativeBearingDeg: 0,
        );
        if (m.direction == TurnDirection.left && d > 6) {
          expect(l.headline, 'CONTINUE STRAIGHT',
              reason: 'at ${w.id} the turn is still ${d.round()} m away');
        }
      }
    });
  });
}
