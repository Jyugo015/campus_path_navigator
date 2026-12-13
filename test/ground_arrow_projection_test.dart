import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/screens/ar_screen.dart';

/// The direction arrow is tipped onto the corridor floor using nothing but
/// the camera's elevation above the horizon. These are the two pure pieces
/// of that mapping, so they can be checked without sensors or a widget.
void main() {
  group('groundArrowTiltDeg', () {
    test('phone flat, screen up: floor seen face-on, arrow stands square', () {
      // Camera aimed straight down — this is the top-down map case, where
      // the arrow should not be foreshortened at all.
      expect(groundArrowTiltDeg(-90), 0);
    });

    test('camera 45 deg down: arrow half laid over', () {
      expect(groundArrowTiltDeg(-45), 45);
    });

    test('phone upright: capped short of edge-on so it stays visible', () {
      // 90 + 0 = 90 would collapse the arrow to a line.
      expect(groundArrowTiltDeg(0), lessThan(90));
      expect(groundArrowTiltDeg(0), 72);
    });

    test('aiming above the horizon does not tilt further than the cap', () {
      expect(groundArrowTiltDeg(30), 72);
    });

    test('never negative when the camera points below straight down', () {
      // Over-rotating past vertical (phone tipped back) must not flip the
      // arrow inside out.
      expect(groundArrowTiltDeg(-120), 0);
    });

    test('rises monotonically as the camera comes up towards the horizon', () {
      var prev = groundArrowTiltDeg(-90);
      for (var e = -85.0; e <= 0; e += 5) {
        final t = groundArrowTiltDeg(e);
        expect(t, greaterThanOrEqualTo(prev),
            reason: 'tilt fell going from below to elevation $e');
        prev = t;
      }
    });
  });

  group('groundArrowDropPx', () {
    test('sits at rest when the camera is 45 deg down', () {
      expect(groundArrowDropPx(-45), 0);
    });

    test('slides down the frame as the phone comes upright', () {
      // Upright, the visible floor is only at the very bottom of the frame.
      expect(groundArrowDropPx(0), greaterThan(groundArrowDropPx(-30)));
      expect(groundArrowDropPx(-30), greaterThan(groundArrowDropPx(-45)));
    });

    test('clamped at both ends', () {
      expect(groundArrowDropPx(-90), 0);
      expect(groundArrowDropPx(90), 110);
    });

    test('stays on screen for every reachable elevation', () {
      for (var e = -90.0; e <= 90; e += 5) {
        final d = groundArrowDropPx(e);
        expect(d, inInclusiveRange(0, 110));
      }
    });
  });

  group('typical AR hold', () {
    test('walking with the phone tilted ~25 deg down reads as a floor decal',
        () {
      // The pose a user actually walks in: not flat, not upright. The arrow
      // should be strongly foreshortened but not collapsed, and pushed
      // below centre onto the floor rather than floating at eye level.
      const walking = -25.0;
      expect(groundArrowTiltDeg(walking), inInclusiveRange(60, 72));
      expect(groundArrowDropPx(walking), greaterThan(0));
    });
  });
}
