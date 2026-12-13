/// Counts footfalls from the magnitude of user acceleration (gravity already
/// removed).
///
/// The naive version this replaces was `magnitude > 1.2 && 300ms since last`.
/// During steady walking the magnitude almost never drops back under 1.2, so
/// that test was really a 300 ms metronome: it fired at 3.3 steps/s regardless
/// of the true cadence (~2 steps/s), advancing dead reckoning roughly twice as
/// fast as the user actually walked. On site that meant the "turn left" prompt
/// arrived halfway down the corridor.
///
/// Fixed thresholds have the mirror-image failure: a heavy gait (or a phone
/// held against the body) never dips under the re-arm level, and the detector
/// counts one step for the whole walk. So both levels track a slow-moving
/// average of the signal instead of being absolute — one count per oscillation
/// about the baseline, whatever the baseline happens to be.
class StepDetector {
  /// Smoothing on the working signal; lower = smoother, laggier.
  final double fastAlpha;

  /// Smoothing on the baseline. Must be far slower than [fastAlpha] so the
  /// baseline is the walk's DC level, not the current peak.
  final double dcAlpha;

  /// How far above/below the baseline the signal must swing, m/s^2.
  final double hysteresis;

  /// Absolute floor, m/s^2 — stops desk vibration and phone fidgeting from
  /// registering as walking.
  final double minPeak;

  /// Floor on the interval between steps — caps cadence at a sane maximum.
  final Duration refractory;

  /// Samples to swallow while the baseline settles. Both averages start at
  /// zero, so without this the first real motion looks like a huge excursion
  /// above the baseline and registers a phantom step.
  final int warmupSamples;

  StepDetector({
    this.fastAlpha = 0.35,
    this.dcAlpha = 0.02,
    this.hysteresis = 0.35,
    this.minPeak = 1.0,
    this.refractory = const Duration(milliseconds: 250),
    this.warmupSamples = 25,
  });

  double _fast = 0;
  double _dc = 0;
  int _samples = 0;
  bool _armed = true;
  DateTime _lastStep = DateTime.fromMillisecondsSinceEpoch(0);

  // Extremes of the smoothed signal since the last footfall, which give the
  // swing of one step. A gentle stroll and a brisk walk differ mainly in
  // this amplitude, so it is what lets StepLengthModel tell them apart.
  double _winMin = double.infinity;
  double _winMax = double.negativeInfinity;
  double _lastAmplitude = 0;

  /// Smoothed acceleration magnitude, for debug overlays.
  double get magnitude => _fast;

  /// Running baseline the thresholds float on, for debug overlays.
  double get baseline => _dc;

  /// Peak-to-trough swing of the step that just completed, m/s^2 — read it
  /// when [onSample] has just returned true. Zero before the first step.
  double get lastStepAmplitude => _lastAmplitude;

  /// Feed one sample. Returns true when this sample completes a step.
  bool onSample(double rawMagnitude, DateTime now) {
    _fast += (rawMagnitude - _fast) * fastAlpha;
    _dc += (rawMagnitude - _dc) * dcAlpha;
    if (_samples < warmupSamples) {
      _samples++;
      return false;
    }

    if (_fast < _winMin) _winMin = _fast;
    if (_fast > _winMax) _winMax = _fast;

    if (_armed && _fast > _dc + hysteresis && _fast > minPeak) {
      _armed = false;
      if (now.difference(_lastStep) >= refractory) {
        _lastStep = now;
        _closeAmplitudeWindow();
        return true;
      }
    } else if (!_armed && _fast < _dc - hysteresis * 0.5) {
      _armed = true;
    }
    return false;
  }

  /// Bank the swing of the step that just ended and start measuring the
  /// next one from where this sample left the signal.
  void _closeAmplitudeWindow() {
    final span = _winMax - _winMin;
    _lastAmplitude = span.isFinite && span > 0 ? span : 0;
    _winMin = _fast;
    _winMax = _fast;
  }

  void reset() {
    _fast = 0;
    _dc = 0;
    _samples = 0;
    _armed = true;
    _lastStep = DateTime.fromMillisecondsSinceEpoch(0);
    _winMin = double.infinity;
    _winMax = double.negativeInfinity;
    _lastAmplitude = 0;
  }
}
