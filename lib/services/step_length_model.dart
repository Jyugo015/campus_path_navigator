import 'dart:math';

/// How far one footfall carries the user.
///
/// The original model was a single constant, 0.7 m for everybody. Real step
/// length varies about twice over:
///
///   * between people — roughly 0.41 x height, so 0.63 m at 1.55 m tall
///     against 0.76 m at 1.85 m;
///   * within one person — a stroll is near 0.6 m and a brisk walk near
///     0.85 m, which is the larger of the two effects.
///
/// Against a fixed 0.7 that is up to +27% / -18% on distance travelled, and
/// dead reckoning integrates it: over a 25 m corridor two testers end up
/// about 11 m apart. Snapping to the route cannot rescue this — it projects
/// onto the path, so it removes lateral error but never along-track error,
/// and a dot that has run past a junction snaps onto the NEXT segment and
/// calls the turn early.
enum StepLengthMode {
  /// One constant for everyone — the original behaviour, kept so a walk can
  /// be repeated both ways and the two compared.
  fixed,

  /// Weinberg: length scales with the vertical swing of each step, which
  /// grows with both stride and pace, so it adapts to the person AND to how
  /// fast they happen to be walking.
  weinberg,
}

class StepLengthModel {
  /// Which estimator to use. Switchable at runtime so one site visit yields
  /// a fixed-vs-dynamic comparison instead of a single impression.
  StepLengthMode mode;

  /// The constant used by [StepLengthMode.fixed], metres.
  double fixedMeters;

  /// Weinberg gain, metres per (m/s^2)^(1/4). The per-user knob that
  /// replaces [fixedMeters]; far less sensitive than a raw step length
  /// because the amplitude term already absorbs pace.
  double k;

  /// Plausible human step length, metres. A jolt — a door slamming, the
  /// phone knocked — can produce an amplitude far outside walking, and
  /// without a clamp that single sample teleports the dot down the corridor.
  final double minMeters, maxMeters;

  StepLengthModel({
    this.mode = StepLengthMode.weinberg,
    this.fixedMeters = 0.7,
    double? k,
    this.minMeters = 0.4,
    this.maxMeters = 1.0,
  }) : k = k ?? defaultK;

  /// Chosen so that an average walking swing reproduces the old 0.7 m, which
  /// keeps the dynamic model anchored to the one value already validated on
  /// site rather than starting somewhere new.
  static final double defaultK = 0.7 / _referenceRoot;

  /// Peak-to-trough acceleration of an unhurried walk, m/s^2.
  static const double referenceAmplitude = 6.0;
  static final double _referenceRoot = pow(referenceAmplitude, 0.25).toDouble();

  /// Seed [k] from body height, so a new user starts near their own stride
  /// instead of near the developer's. Step (not stride) is about 0.41 of
  /// height for normal walking.
  static double kForHeight(double heightMeters) =>
      0.41 * heightMeters / _referenceRoot;

  /// Length of the step that just completed.
  ///
  /// [amplitude] is the peak-to-trough swing of the acceleration magnitude
  /// over that step, from `StepDetector.lastStepAmplitude`.
  double lengthFor(double amplitude) {
    if (mode == StepLengthMode.fixed) return fixedMeters;
    // A non-positive amplitude means the detector fired without a usable
    // window (the very first step after a reset). Fall back rather than
    // taking the root of zero and standing still.
    if (amplitude <= 0) return fixedMeters.clamp(minMeters, maxMeters);
    final raw = k * pow(amplitude, 0.25).toDouble();
    return raw.clamp(minMeters, maxMeters);
  }
}
