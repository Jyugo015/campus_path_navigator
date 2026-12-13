import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

import '../models/indoor_graph.dart';
import 'indoor_pathfinder.dart';
import 'step_detector.dart';
import 'step_length_model.dart';

enum PositionSource { qr, manual, entrance, deadReckoning, simulated }

class PositionEstimate {
  final String building;
  final double x, y; // meters, building-local frame
  final int floor;

  /// Device heading in the building-plan frame (0 = plan +y, clockwise).
  final double headingDeg;

  /// 1.0 right after an anchor; decays with dead-reckoned steps.
  final double confidence;
  final PositionSource source;

  const PositionEstimate({
    required this.building,
    required this.x,
    required this.y,
    required this.floor,
    required this.headingDeg,
    required this.confidence,
    required this.source,
  });
}

/// Produces a stream of indoor position estimates.
///
/// Anchors (QR scan / manual pick / entrance default) set the absolute
/// position. Between anchors, live mode advances position by step
/// detection along the device heading, snapped to the route path.
/// Simulation mode walks the estimate along a route on a timer — the UI
/// cannot tell the difference, which is what makes Phase 1 demoable.
class IndoorPositioningService {
  final BuildingGraph graph;

  /// Route to snap dead-reckoned positions to (set/updated by the screen).
  IndoorRoute? route;

  static const double _snapMaxDistance = 3.0;
  static const double _confidenceDecayPerStep = 0.01;

  /// Footfall detection — see [StepDetector] for why this is not a plain
  /// threshold test.
  final StepDetector stepDetector = StepDetector();

  /// How far each footfall carries the user — see [StepLengthModel] for why
  /// this is no longer one constant. Exposed so the debug overlay can switch
  /// modes mid-walk.
  final StepLengthModel stepLength = StepLengthModel();

  /// Length credited to the most recent step, metres — debug overlay only.
  double lastStepLength = 0;

  final _controller = StreamController<PositionEstimate>.broadcast();
  Stream<PositionEstimate> get stream => _controller.stream;

  PositionEstimate? _current;
  PositionEstimate? get current => _current;

  int stepCount = 0;

  // Live sensors
  StreamSubscription? _accelSub;
  double _headingPlanDeg = 0; // fed by HeadingService via [updateHeading]
  bool _liveActive = false;

  // Simulation
  Timer? _simTimer;
  final _rng = Random();

  IndoorPositioningService({required this.graph});

  bool get isSimulating => _simTimer != null;

  /// Sets the absolute position to a graph node (QR scan, manual pick or
  /// entrance default).
  void anchorAt(IndoorNode node, PositionSource source) {
    stepCount = 0;
    _emit(PositionEstimate(
      building: graph.building,
      x: node.x,
      y: node.y,
      floor: node.floor,
      headingDeg: _headingPlanDeg,
      confidence: 1.0,
      source: source,
    ));
  }

  /// The user confirmed a floor change (stairs card tap): jump to the
  /// landing node on the new floor.
  void confirmFloorChange(IndoorNode landing) =>
      anchorAt(landing, PositionSource.manual);

  // ── Live dead reckoning (Phase 2) ─────────────────────────────────

  /// Latest smoothed TRUE heading from HeadingService, converted here to
  /// the plan frame using the building's north offset.
  void updateHeading(double trueHeadingDeg) {
    _headingPlanDeg = (trueHeadingDeg - graph.northOffsetDeg + 360) % 360;
    final c = _current;
    if (c != null && !isSimulating) {
      _emit(PositionEstimate(
        building: c.building,
        x: c.x,
        y: c.y,
        floor: c.floor,
        headingDeg: _headingPlanDeg,
        confidence: c.confidence,
        source: c.source,
      ));
    }
  }

  void startLiveTracking() {
    if (_liveActive) return;
    _liveActive = true;
    _accelSub = userAccelerometerEventStream(
            samplingPeriod: SensorInterval.gameInterval)
        .listen(_onAccel);
  }

  void stopLiveTracking() {
    _liveActive = false;
    _accelSub?.cancel();
    _accelSub = null;
  }

  void _onAccel(UserAccelerometerEvent e) {
    final magnitude = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (stepDetector.onSample(magnitude, DateTime.now())) {
      _onStep();
    }
  }

  void _onStep() {
    final c = _current;
    if (c == null || isSimulating) return;
    // Pause advancement while waiting at a floor transition.
    stepCount++;

    lastStepLength = stepLength.lengthFor(stepDetector.lastStepAmplitude);
    final rad = _headingPlanDeg * pi / 180;
    var nx = c.x + sin(rad) * lastStepLength;
    var ny = c.y + cos(rad) * lastStepLength;

    // Snap to the route: project onto the nearest same-floor route edge;
    // within tolerance, use the projected point (kills lateral drift).
    final snapped = _snapToRoute(nx, ny, c.floor);
    if (snapped != null) {
      nx = snapped.$1;
      ny = snapped.$2;
    }

    _emit(PositionEstimate(
      building: c.building,
      x: nx,
      y: ny,
      floor: c.floor,
      headingDeg: _headingPlanDeg,
      confidence: max(0, c.confidence - _confidenceDecayPerStep),
      source: PositionSource.deadReckoning,
    ));
  }

  (double, double)? _snapToRoute(double x, double y, int floor) {
    final r = route;
    if (r == null) return null;
    double bestD = double.infinity;
    (double, double)? best;
    for (final seg in r.segments) {
      if (seg.isVertical || seg.from.floor != floor) continue;
      final proj = _project(x, y, seg.from.x, seg.from.y, seg.to.x, seg.to.y);
      if (proj.$3 < bestD) {
        bestD = proj.$3;
        best = (proj.$1, proj.$2);
      }
    }
    return (best != null && bestD <= _snapMaxDistance) ? best : null;
  }

  static (double, double, double) _project(
      double px, double py, double ax, double ay, double bx, double by) {
    final abx = bx - ax, aby = by - ay;
    final len2 = abx * abx + aby * aby;
    final t = len2 == 0
        ? 0.0
        : (((px - ax) * abx + (py - ay) * aby) / len2).clamp(0.0, 1.0);
    final x = ax + t * abx, y = ay + t * aby;
    final dx = px - x, dy = py - y;
    return (x, y, sqrt(dx * dx + dy * dy));
  }

  // ── Simulation (Phase 1 demo + debugging) ─────────────────────────

  /// Walks the estimate along [simRoute] at [speed] m/s with optional
  /// injected noise, emitting ~5 estimates per second. Vertical segments
  /// are traversed over a fixed 3 s pause (auto floor change).
  void startSimulation(
    IndoorRoute simRoute, {
    double speed = 1.2,
    double headingNoiseDeg = 0,
    double stepNoiseFrac = 0,
  }) {
    stopSimulation();
    stopLiveTracking();

    var segIdx = 0;
    var along = 0.0;
    const tick = Duration(milliseconds: 200);

    anchorAt(simRoute.waypoints.first, PositionSource.simulated);

    _simTimer = Timer.periodic(tick, (t) {
      if (segIdx >= simRoute.segments.length) {
        stopSimulation();
        return;
      }
      final seg = simRoute.segments[segIdx];

      if (seg.isVertical) {
        // Simulate the climb as a short pause, then pop out on the new floor.
        along += speed * tick.inMilliseconds / 1000;
        if (along >= 3.6) {
          // ~3 s at default speed
          segIdx++;
          along = 0;
          _emitSimAt(seg.to, seg, simRoute, segIdx, headingNoiseDeg);
        }
        return;
      }

      final noisyStep = speed *
          tick.inMilliseconds /
          1000 *
          (1 + (stepNoiseFrac == 0 ? 0 : (_rng.nextDouble() * 2 - 1) * stepNoiseFrac));
      along += noisyStep;
      if (along >= seg.distance) {
        segIdx++;
        along = 0;
        if (segIdx >= simRoute.segments.length) {
          _emitSimAt(simRoute.destination, seg, simRoute, segIdx, headingNoiseDeg);
          stopSimulation();
          return;
        }
      }
      final cur = simRoute.segments[min(segIdx, simRoute.segments.length - 1)];
      final frac = cur.distance == 0 ? 0.0 : (along / cur.distance).clamp(0.0, 1.0);
      final x = cur.from.x + (cur.to.x - cur.from.x) * frac;
      final y = cur.from.y + (cur.to.y - cur.from.y) * frac;
      final noise = headingNoiseDeg == 0
          ? 0.0
          : (_rng.nextDouble() * 2 - 1) * headingNoiseDeg;
      _emit(PositionEstimate(
        building: graph.building,
        x: x,
        y: y,
        floor: cur.from.floor,
        headingDeg: (cur.bearingDeg + noise + 360) % 360,
        confidence: 1.0,
        source: PositionSource.simulated,
      ));
    });
  }

  void _emitSimAt(IndoorNode node, RouteSegment seg, IndoorRoute r, int segIdx,
      double noiseDeg) {
    final heading = segIdx < r.segments.length
        ? r.segments[segIdx].bearingDeg
        : seg.bearingDeg;
    _emit(PositionEstimate(
      building: graph.building,
      x: node.x,
      y: node.y,
      floor: node.floor,
      headingDeg: heading,
      confidence: 1.0,
      source: PositionSource.simulated,
    ));
  }

  void stopSimulation() {
    _simTimer?.cancel();
    _simTimer = null;
  }

  void _emit(PositionEstimate p) {
    _current = p;
    if (!_controller.isClosed) _controller.add(p);
  }

  void dispose() {
    stopSimulation();
    stopLiveTracking();
    _controller.close();
  }
}
