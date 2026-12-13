import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/services/step_detector.dart';

/// Feeds [seconds] of a synthetic gait signal at [cadenceHz] footfalls per
/// second, sampled at 50 Hz, and returns how many steps were detected.
int _walk(StepDetector d,
    {required double cadenceHz,
    double seconds = 10,
    double amplitude = 2.5,
    double offset = 1.3}) {
  var steps = 0;
  final start = DateTime(2026);
  const dt = 0.02; // 50 Hz
  for (var t = 0.0; t < seconds; t += dt) {
    // One acceleration hump per footfall, never dropping to zero between
    // them — this is what real walking looks like and what broke the old
    // plain-threshold detector.
    final mag = offset + amplitude * pow(sin(pi * cadenceHz * t).abs(), 2);
    final now = start.add(Duration(microseconds: (t * 1e6).round()));
    if (d.onSample(mag.toDouble(), now)) steps++;
  }
  return steps;
}

void main() {
  group('StepDetector', () {
    test('counts one step per gait cycle at a normal cadence', () {
      final steps =
          _walk(StepDetector(), cadenceHz: 2, seconds: 10, offset: 0.3);
      // 2 Hz for 10 s = 20 footfalls; allow a couple of edge effects.
      expect(steps, inInclusiveRange(18, 22));
    });

    test('tracks a slow walk', () {
      final steps =
          _walk(StepDetector(), cadenceHz: 1.4, seconds: 10, offset: 0.3);
      expect(steps, inInclusiveRange(12, 16));
    });

    test('still counts a heavy gait that never returns to rest', () {
      // Signal swings 1.3 -> 3.8 and never comes near zero. A fixed re-arm
      // threshold would latch after the first step and report a 20-step walk
      // as 1; the floating baseline handles it.
      final steps =
          _walk(StepDetector(), cadenceHz: 2, seconds: 10, offset: 1.3);
      expect(steps, inInclusiveRange(18, 22));
    });

    // A weak signal riding on a big DC offset (phone pressed to the body).
    // The baseline keeps it working, but the low swing costs some cycles —
    // an UNDER-count, which is the safe direction: the dot lags behind the
    // walker rather than running ahead of them.
    test('degrades gracefully on a weak signal with a big offset', () {
      final steps = _walk(StepDetector(),
          cadenceHz: 2, seconds: 10, offset: 5.0, amplitude: 1.5);
      expect(steps, inInclusiveRange(13, 22));
    });

    test('does not free-run when the signal stays above the threshold', () {
      // The old detector fired every 300 ms here — 33 phantom steps.
      final d = StepDetector();
      var steps = 0;
      final start = DateTime(2026);
      for (var t = 0.0; t < 10; t += 0.02) {
        final now = start.add(Duration(microseconds: (t * 1e6).round()));
        if (d.onSample(3.0, now)) steps++; // sustained, no oscillation
      }
      expect(steps, 1, reason: 'a constant signal is one rising edge, not a walk');
    });

    // Standing still and fidgeting must not walk the user down the corridor.
    // One stray count over 10 s is 0.7 m of drift, which route snapping
    // absorbs; a stream of them would not be.
    test('at most one false step during stationary jitter', () {
      final d = StepDetector();
      var steps = 0;
      final start = DateTime(2026);
      final rng = Random(1);
      for (var t = 0.0; t < 10; t += 0.02) {
        final now = start.add(Duration(microseconds: (t * 1e6).round()));
        if (d.onSample(rng.nextDouble() * 1.2, now)) steps++;
      }
      expect(steps, lessThanOrEqualTo(1));
    });

    test('cadence is capped by the refractory period', () {
      final steps = _walk(StepDetector(), cadenceHz: 8, seconds: 10);
      expect(steps, lessThanOrEqualTo(41)); // 250 ms floor => max ~4/s
    });
  });
}
