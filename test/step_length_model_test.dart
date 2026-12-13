import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/services/step_detector.dart';
import 'package:campus_path_navigator/services/step_length_model.dart';

/// Feeds synthetic gait to the detector and returns the amplitude it
/// measured for each step it counted.
///
/// [amplitude] is the peak-to-trough swing of the acceleration magnitude —
/// the thing that separates a stroll from a brisk walk, and so the thing the
/// Weinberg model reads. [cadence] is steps per second.
List<double> _walk({
  required double amplitude,
  required double cadence,
  required int seconds,
  double baseline = 10.0,
  int hz = 50,
}) {
  final det = StepDetector();
  final amplitudes = <double>[];
  var t = DateTime(2026, 8, 17, 9);
  final total = seconds * hz;
  for (var i = 0; i < total; i++) {
    final phase = 2 * pi * cadence * i / hz;
    final sample = baseline + amplitude / 2 * sin(phase);
    if (det.onSample(sample, t)) amplitudes.add(det.lastStepAmplitude);
    t = t.add(Duration(microseconds: (1e6 / hz).round()));
  }
  return amplitudes;
}

void main() {
  group('StepDetector amplitude window', () {
    test('measures a bigger swing for a more vigorous walk', () {
      final gentle = _walk(amplitude: 3, cadence: 1.6, seconds: 8);
      final brisk = _walk(amplitude: 9, cadence: 2.2, seconds: 8);

      expect(gentle, isNotEmpty);
      expect(brisk, isNotEmpty);

      // Skip the first reading of each: its window opens at reset, before a
      // full stride has been seen.
      final gentleAvg =
          gentle.skip(1).reduce((a, b) => a + b) / (gentle.length - 1);
      final briskAvg =
          brisk.skip(1).reduce((a, b) => a + b) / (brisk.length - 1);

      expect(briskAvg, greaterThan(gentleAvg * 1.5),
          reason: 'a 3x larger swing must register as clearly larger');
    });

    test('is zero before any step and survives reset', () {
      final det = StepDetector();
      expect(det.lastStepAmplitude, 0);
      det.reset();
      expect(det.lastStepAmplitude, 0);
    });

    test('does not carry a jolt into the following step', () {
      // One large spike, then quiet: the step after the spike must not
      // inherit the spike's swing.
      final det = StepDetector();
      var t = DateTime(2026, 8, 17, 9);
      var afterSpike = <double>[];
      for (var i = 0; i < 500; i++) {
        final sample = i == 200 ? 40.0 : 10 + 2 * sin(2 * pi * 2 * i / 50);
        if (det.onSample(sample, t)) afterSpike.add(det.lastStepAmplitude);
        t = t.add(const Duration(milliseconds: 20));
      }
      // The tail of the walk is quiet gait, so its amplitudes must be back
      // in the normal range rather than stuck at the spike's size.
      expect(afterSpike.last, lessThan(15));
    });
  });

  group('StepLengthModel', () {
    test('fixed mode ignores amplitude entirely', () {
      final m = StepLengthModel(mode: StepLengthMode.fixed, fixedMeters: 0.7);
      expect(m.lengthFor(2), 0.7);
      expect(m.lengthFor(20), 0.7);
    });

    test('default gain reproduces the validated 0.7 m at an average walk', () {
      final m = StepLengthModel();
      expect(m.lengthFor(StepLengthModel.referenceAmplitude), closeTo(0.7, 1e-9));
    });

    test('a faster, harder walk yields a longer step', () {
      final m = StepLengthModel();
      expect(m.lengthFor(9), greaterThan(m.lengthFor(4)));
    });

    test('grows with the fourth root, not linearly', () {
      // Doubling the swing must lengthen the step by about 2^(1/4) = 1.19,
      // not by 2 — this compression is the whole point of the model.
      final m = StepLengthModel();
      final ratio = m.lengthFor(8) / m.lengthFor(4);
      expect(ratio, closeTo(pow(2, 0.25).toDouble(), 1e-9));
    });

    test('clamps to a plausible human step', () {
      final m = StepLengthModel();
      // A dropped phone or a slammed door produces an absurd swing; without
      // the clamp that one sample teleports the dot down the corridor.
      expect(m.lengthFor(400), m.maxMeters);
      expect(m.lengthFor(0.001), m.minMeters);
    });

    test('a zero amplitude falls back rather than collapsing to nothing', () {
      final m = StepLengthModel();
      expect(m.lengthFor(0), greaterThan(0));
    });

    test('taller users are seeded with a longer step', () {
      final short = StepLengthModel(k: StepLengthModel.kForHeight(1.55));
      final tall = StepLengthModel(k: StepLengthModel.kForHeight(1.85));
      final amp = StepLengthModel.referenceAmplitude;
      expect(tall.lengthFor(amp), greaterThan(short.lengthFor(amp)));
      // Sanity against the 0.41 x height rule the seed comes from.
      expect(short.lengthFor(amp), closeTo(0.41 * 1.55, 1e-9));
      expect(tall.lengthFor(amp), closeTo(0.41 * 1.85, 1e-9));
    });
  });

  group('end to end: two people, same corridor', () {
    test('dynamic mode narrows the gap that a fixed 0.7 leaves open', () {
      // Two testers walking the same 25 m corridor: one short and gentle,
      // one tall and brisk. Their true step lengths differ, so a single
      // constant must mis-credit at least one of them.
      const trueShort = 0.58, trueTall = 0.82;
      const corridor = 25.0;

      final shortAmps = _walk(amplitude: 3.5, cadence: 1.7, seconds: 10);
      final tallAmps = _walk(amplitude: 8.5, cadence: 2.2, seconds: 10);
      final shortAmp = shortAmps.skip(1).last;
      final tallAmp = tallAmps.skip(1).last;

      double credited(StepLengthModel m, double trueLen, double amp) {
        final steps = corridor / trueLen; // steps they actually take
        return steps * m.lengthFor(amp); // distance the app credits them
      }

      final fixed = StepLengthModel(mode: StepLengthMode.fixed);
      final dynamicModel = StepLengthModel();

      final fixedSpread =
          (credited(fixed, trueShort, shortAmp) - credited(fixed, trueTall, tallAmp))
              .abs();
      final dynamicSpread = (credited(dynamicModel, trueShort, shortAmp) -
              credited(dynamicModel, trueTall, tallAmp))
          .abs();

      expect(dynamicSpread, lessThan(fixedSpread),
          reason: 'the whole point is to shrink the between-tester spread');
    });
  });
}
