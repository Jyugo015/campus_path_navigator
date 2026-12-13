import 'dart:async';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/floor_plan_data.dart';
import '../data/indoor_graph_data.dart';
import '../models/indoor_graph.dart';
import '../models/location.dart';
import '../services/heading_service.dart';
import '../services/indoor_nav_controller.dart';
import '../services/indoor_pathfinder.dart';
import '../services/indoor_positioning_service.dart';
import '../services/step_length_model.dart';
import '../widgets/anchor_thumb.dart';
import '../widgets/indoor_minimap_widget.dart';

// ── Ground projection of the direction arrow ──────────────────────────
//
// The arrow used to be a flat `Transform.rotate` pasted over the camera
// feed: it stayed the same size and the same place on screen however the
// phone was held, which reads as a HUD, not as something in the room. It
// now tips with the camera so it appears to lie on the corridor floor.
//
// Both functions below are pure and take the camera elevation from
// HeadingService.elevationDeg (0 = level, negative = aimed at the floor),
// so the mapping can be unit-tested without any sensors.

/// Strength of the perspective foreshortening (Matrix4 entry 3,2). Tuned
/// against the ~112 px tall arrow; larger converges harder.
const double _groundPerspective = 0.0015;

/// Never lay the arrow fully edge-on — at exactly 90 it collapses to a
/// line and disappears. Real AR keeps it visible because the arrow sits
/// metres away; here the cap stands in for that distance.
const double _maxGroundTiltDeg = 72;

/// How far to tip the arrow away from the viewer, in degrees.
///
/// Aim the camera at the horizon (elevation 0) and the floor is seen
/// almost edge-on, so the arrow lies nearly flat. Aim it straight down
/// (-90) and the floor is face-on, so the arrow stands square to the
/// screen like a top-down map. Hence tilt = 90 + elevation.
double groundArrowTiltDeg(double cameraElevationDeg) =>
    (90 + cameraElevationDeg).clamp(0.0, _maxGroundTiltDeg);

/// How far down the screen to slide the arrow, in logical pixels.
///
/// The patch of floor a walking user can see sits low in the frame when
/// the phone is upright and rises towards the middle as they tilt down.
/// Without this the arrow floats at eye level, on the far wall.
double groundArrowDropPx(double cameraElevationDeg) =>
    ((cameraElevationDeg + 45) * 2.2).clamp(0.0, 110.0);

/// How close a turn must be before it takes over the headline. Below this
/// the user is at the junction; above it they are still walking towards it.
const double _manoeuvreImminentMeters = 6;

String _lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// The two lines under the arrow: what to do now, and what is coming.
///
/// `IndoorNavController.nextManoeuvre` skips "Continue straight" so the
/// countdown targets a real turn — but used alone as the headline it told a
/// user walking a 33 m straight corridor to "TURN LEFT" from the first step.
/// `activeInstruction` does not rescue it either: on that same route it
/// becomes "Turn left" 22 m out, because no straight instruction remains
/// between there and the junction.
///
/// So the headline is decided by DISTANCE: if the manoeuvre is out of reach,
/// what to do now is keep walking, whatever the instruction list says.
({String headline, String sub}) arManoeuvreLabels({
  required String manoeuvreText,
  required TurnDirection manoeuvreDirection,
  required double distanceToManoeuvre,
  required double relativeBearingDeg,
}) {
  final turnAround = relativeBearingDeg.abs() > 120;
  final distance = '${distanceToManoeuvre.round()} m';
  if (turnAround) return (headline: 'TURN AROUND', sub: distance);

  // An arrival is not something to brace for, so it may lead early — it
  // already reads as an instruction to keep going.
  final leads = distanceToManoeuvre <= _manoeuvreImminentMeters ||
      manoeuvreDirection == TurnDirection.arrive;
  if (leads) return (headline: manoeuvreText.toUpperCase(), sub: distance);

  return (
    headline: 'CONTINUE STRAIGHT',
    sub: 'then ${_lowerFirst(manoeuvreText)} in $distance',
  );
}

/// Luminance-preserving desaturation, used to drain the arrow of colour
/// while the compass is not reporting. Rec. 601 weights.
const List<double> _greyscale = <double>[
  0.299, 0.587, 0.114, 0, 0, //
  0.299, 0.587, 0.114, 0, 0, //
  0.299, 0.587, 0.114, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// Arguments for the '/ar' route.
class ArNavArgs {
  final CampusLocation location;

  /// True when pushed from outdoor navigation (user just reached the
  /// building) — the start picker then pre-suggests the main entrance.
  final bool fromHandoff;

  const ArNavArgs({required this.location, this.fromHandoff = false});
}

class ARIndoorScreen extends StatefulWidget {
  final CampusLocation destination;
  final bool fromHandoff;

  const ARIndoorScreen({
    super.key,
    required this.destination,
    this.fromHandoff = false,
  });

  @override
  State<ARIndoorScreen> createState() => _ARIndoorScreenState();
}

class _ARIndoorScreenState extends State<ARIndoorScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  bool _cameraReady = false;
  bool _cameraError = false;

  // Navigation state
  BuildingGraph? _graph;
  IndoorNode? _destinationNode;
  IndoorNavController? _nav;
  IndoorPositioningService? _positioning;
  StreamSubscription<PositionEstimate>? _posSub;
  StreamSubscription? _magSub;
  StreamSubscription? _elevSub;
  HeadingService? _heading;

  /// Camera elevation, driving the arrow's ground projection. Kept out of
  /// setState so the tilt stays smooth on its own sensor cadence instead of
  /// riding on position updates. Starts at a typical AR hold.
  final ValueNotifier<double> _camElevation = ValueNotifier<double>(-30);

  /// True when no usable compass sample has arrived for [_headingStaleAfter].
  ///
  /// HeadingService drops samples when the phone is near flat or is being
  /// shaken, and dead reckoning then keeps advancing the dot along the LAST
  /// known heading — silently, which is the dangerous part. The arrow greys
  /// out and says so instead of confidently pointing at a stale bearing.
  final ValueNotifier<bool> _headingStale = ValueNotifier<bool>(true);
  DateTime? _lastHeadingAt;
  Timer? _staleTimer;
  static const _headingStaleAfter = Duration(seconds: 2);

  /// Field-testing overlay: live sensor numbers plus the fixed/dynamic step
  /// length switch, so one corridor walk yields a comparison instead of an
  /// impression. Off by default; tapped open from the top bar.
  bool _showDebug = false;
  bool _noIndoorMap = false;
  bool _startPending = true; // waiting for start-point selection
  bool _showRerouteToast = false;

  /// Step-free routing: avoid stairs, use the lift. Only offered in
  /// buildings that actually have one (Block B).
  bool _stepFree = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnim =
        Tween<double>(begin: 0.85, end: 1.0).animate(_pulseController);

    _initCamera();
    _initNavigation();
  }

  // ── Setup ───────────────────────────────────────────────────────────

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _cameraError = true);
        return;
      }
      final controller = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (mounted) {
        setState(() {
          _cameraController = controller;
          _cameraReady = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _cameraError = true);
    }
  }

  void _initNavigation() {
    final resolved = resolveIndoorDestination(widget.destination.id);
    if (resolved == null) {
      setState(() => _noIndoorMap = true);
      return;
    }
    _graph = resolved.graph;
    _destinationNode = resolved.node;
    _positioning = IndoorPositioningService(graph: resolved.graph);
    _posSub = _positioning!.stream.listen(_onPosition);

    // Live compass heading — tilt-compensated, so it stays correct with the
    // phone held upright for AR. Ignored while simulating.
    _heading = HeadingService()..start();
    _magSub = _heading!.stream.listen((trueHeading) {
      _lastHeadingAt = DateTime.now();
      _headingStale.value = false;
      _positioning?.updateHeading(trueHeading);
    });
    _elevSub =
        _heading!.elevationStream.listen((deg) => _camElevation.value = deg);

    // Staleness is the ABSENCE of samples, so no stream can announce it —
    // it has to be noticed on a clock.
    _staleTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final last = _lastHeadingAt;
      _headingStale.value = last == null ||
          DateTime.now().difference(last) > _headingStaleAfter;
    });

    // Always ask where the user is, handoff or not. Silently assuming an
    // entrance was wrong often enough to matter — Block A has doors on three
    // different floors — and the picker is the same one the building detail
    // screen already uses. On a handoff the likely door is pre-suggested, so
    // it stays a single tap.
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartPicker());
  }


  void _startFrom(IndoorNode startNode, PositionSource source) {
    final graph = _graph!;
    final route = IndoorPathfinder.findRoute(
        graph, startNode.id, _destinationNode!.id,
        accessibleOnly: _stepFree);
    if (route == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_stepFree
              ? 'No step-free route from that starting point.'
              : 'No route found from that starting point.')));
      return;
    }
    setState(() {
      _nav = IndoorNavController(
          graph: graph, route: route, accessibleOnly: _stepFree);
      _positioning!.route = route;
      _startPending = false;
    });
    _positioning!.anchorAt(startNode, source);
    _positioning!.startLiveTracking();
  }

  void _onPosition(PositionEstimate p) {
    final nav = _nav;
    if (nav == null || !mounted) return;
    final rerouted = nav.update(p);
    if (rerouted) {
      _positioning!.route = nav.route;
      _showRerouteToast = true;
      Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _showRerouteToast = false);
      });
    }
    setState(() {});
  }

  // ── Start picker / re-anchor ────────────────────────────────────────

  Future<void> _showStartPicker() async {
    final graph = _graph;
    if (graph == null || !mounted) return;
    final anchors =
        graph.anchors.where((node) => node.id != 'bb_g_qr_entr').toList();
    final selected = await showModalBottomSheet<IndoorNode>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      // Without this the route strips the top padding and the sheet can run
      // under the status bar / notch, clipping the heading.
      useSafeArea: true,
      showDragHandle: true,
      constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _StartPickerSheet(
        anchors: anchors,
        // Only hint on the first pick after an outdoor handoff — re-anchoring
        // mid-route means they've moved, so the entrance is irrelevant.
        suggested: (widget.fromHandoff && _nav == null)
            ? graph.handoffEntrance
            : null,
      ),
    );
    if (!mounted) return;
    if (selected != null) {
      if (_nav == null) {
        _startFrom(selected,
            selected.type == NodeType.entrance
                ? PositionSource.entrance
                : PositionSource.manual);
      } else {
        // Re-anchor mid-navigation.
        _positioning!.anchorAt(selected, PositionSource.manual);
        if (_nav!.reanchorAt(selected.id)) {
          _positioning!.route = _nav!.route;
          setState(() {});
        }
      }
    } else if (_nav == null) {
      // Dismissed without choosing and we can't navigate — leave AR.
      Navigator.pop(context);
    }
  }

  void _startSimulation() {
    final nav = _nav;
    if (nav == null) return;
    _positioning!.startSimulation(nav.route, headingNoiseDeg: 10);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _magSub?.cancel();
    _elevSub?.cancel();
    _staleTimer?.cancel();
    _heading?.dispose();
    _positioning?.dispose();
    _cameraController?.dispose();
    _pulseController.dispose();
    _camElevation.dispose();
    _headingStale.dispose();
    super.dispose();
  }

  // ── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_noIndoorMap) return _buildNoMapScaffold();

    final nav = _nav;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildCameraBackground(),
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.2,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.35),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Stack(
              children: [
                _buildTopBar(),
                if (nav != null) ...[
                  _buildFloorSelector(),
                  if (nav.arrived)
                    Center(child: _buildArrivalCard())
                  else if (nav.awaitingFloorChange)
                    Center(child: _buildFloorChangeCard())
                  else
                    Center(child: _buildDirectionalArrow()),
                  _buildMinimap(),
                  _buildReanchorButton(),
                  if (_graph!.hasAccessibleVerticalRoute)
                    _buildStepFreeToggle(),
                ],
                if (_startPending && !_noIndoorMap)
                  const Center(
                      child:
                          CircularProgressIndicator(color: Colors.white54)),
                if (_showRerouteToast) _buildRerouteToast(),
                if (_showDebug) _buildDebugPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoMapScaffold() {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(title: const Text('AR Navigation')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.map_outlined,
                  size: 56, color: AppTheme.textSecondary),
              const SizedBox(height: 16),
              Text(
                'Indoor map for ${widget.destination.building} is not available yet.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 8),
              const Text(
                'AR indoor navigation currently covers Block B.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraBackground() {
    if (_cameraReady && _cameraController != null) {
      return CameraPreview(_cameraController!);
    }
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A1A2E), Color(0xFF0D0D16)],
        ),
      ),
      child: _cameraError
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.camera_alt_outlined,
                      size: 48,
                      color: Colors.white.withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  Text(
                    'Camera unavailable\nAR overlay active',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )
          : const Center(
              child: CircularProgressIndicator(color: Colors.white54)),
    );
  }

  Widget _buildTopBar() {
    final nav = _nav;
    final remaining = nav?.remainingDistance;
    final etaMin =
        nav == null ? null : max(1, (nav.remainingEta.inSeconds / 60).ceil());
    return Positioned(
      top: 12,
      left: 16,
      right: 16,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.primaryNavy.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  color: Colors.white.withValues(alpha: 0.15), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.navigation, color: Colors.white, size: 14),
                const SizedBox(width: 6),
                Text(
                  nav == null
                      ? 'Choose a starting point'
                      : nav.arrived
                          ? 'Arrived'
                          : 'Arriving in $etaMin min',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (remaining != null && !(nav?.arrived ?? false)) ...[
                  const SizedBox(width: 6),
                  Text(
                    '(${remaining.round()} m)',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => setState(() => _showDebug = !_showDebug),
            child: Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: _showDebug
                    ? AppTheme.primaryBlue.withValues(alpha: 0.85)
                    : Colors.white.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2), width: 1),
              ),
              child: const Icon(Icons.speed, color: Colors.white, size: 18),
            ),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2), width: 1),
              ),
              child: const Icon(Icons.close, color: Colors.white, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloorSelector() {
    final floors = buildingFloorPlans[_graph!.building] ?? const <FloorData>[];
    final currentFloor =
        _positioning?.current?.floor ?? _destinationNode!.floor;
    final routeFloors = _nav?.route.floorsVisited ?? const <int>[];
    return Positioned(
      left: 16,
      top: 80,
      child: Column(
        children: floors.reversed.map((f) {
          final isCurrent = currentFloor == f.level;
          final onRoute = routeFloors.contains(f.level);
          return Container(
            width: 52,
            height: 44,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: isCurrent
                  ? AppTheme.primaryNavy
                  : Colors.black.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCurrent
                    ? Colors.white.withValues(alpha: 0.3)
                    : Colors.white.withValues(alpha: 0.1),
                width: 1,
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Text(
                    f.label == 'Ground' ? 'G' : 'Lvl ${f.level}',
                    style: TextStyle(
                      color: isCurrent
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.5),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onRoute)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1E88E5),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  /// Field-testing panel. Deliberately raw numbers rather than a polished
  /// readout — its job is to make one corridor walk yield the fixed-vs-
  /// dynamic step length comparison and the tilt figures needed to set the
  /// projection constants, instead of "it felt about right".
  Widget _buildDebugPanel() {
    final pos = _positioning;
    final model = pos?.stepLength;
    return Positioned(
      left: 16,
      right: 16,
      bottom: 96,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<double>(
              valueListenable: _camElevation,
              builder: (context, elevation, _) => _debugLine(
                'camera',
                '${elevation.toStringAsFixed(1)}°  '
                    'tilt ${groundArrowTiltDeg(elevation).toStringAsFixed(0)}°  '
                    'drop ${groundArrowDropPx(elevation).toStringAsFixed(0)}px',
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _headingStale,
              builder: (context, stale, _) => _debugLine(
                'heading',
                stale
                    ? 'STALE'
                    : '${(pos?.current?.headingDeg ?? 0).toStringAsFixed(0)}° '
                        '(plan)',
              ),
            ),
            _debugLine(
              'steps',
              '${pos?.stepCount ?? 0}  '
                  'last ${(pos?.lastStepLength ?? 0).toStringAsFixed(2)} m  '
                  'amp ${pos?.stepDetector.lastStepAmplitude.toStringAsFixed(1) ?? '-'}',
            ),
            _debugLine(
              'walked',
              // Steps x the CURRENT length is only indicative under the
              // dynamic model; it is the tape-measure comparison that
              // matters, so keep it obviously approximate.
              '~${((pos?.stepCount ?? 0) * (pos?.lastStepLength ?? 0)).toStringAsFixed(1)} m',
            ),
            const SizedBox(height: 8),
            if (model != null)
              Row(
                children: [
                  const Text('step length',
                      style: TextStyle(color: Colors.white54, fontSize: 10)),
                  const SizedBox(width: 10),
                  for (final m in StepLengthMode.values) ...[
                    GestureDetector(
                      onTap: () => setState(() => model.mode = m),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: model.mode == m
                              ? AppTheme.primaryBlue
                              : Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          m == StepLengthMode.fixed
                              ? 'fixed ${model.fixedMeters.toStringAsFixed(2)}'
                              : 'weinberg k=${model.k.toStringAsFixed(2)}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _debugLine(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(
          children: [
            SizedBox(
              width: 62,
              child: Text(label,
                  style:
                      const TextStyle(color: Colors.white54, fontSize: 10)),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      );

  Widget _buildDirectionalArrow() {
    final nav = _nav!;
    final heading = _positioning?.current?.headingDeg ?? 0;
    final bearing = nav.bearingToNextWaypoint ?? 0;
    var relative = (bearing - heading) % 360;
    if (relative > 180) relative -= 360;
    if (relative < -180) relative += 360;

    // Two-tier label. `nextManoeuvre` deliberately skips "Continue
    // straight" so the countdown targets a real turn, but showing only that
    // meant a 33 m straight corridor ending in one left turn read "TURN
    // LEFT" from the very first step — the user is walking straight and
    // being told to turn. So the headline says what to do NOW and the
    // manoeuvre demotes to a "then ..." line until it is actually close.
    final manoeuvre = nav.nextManoeuvre;
    final labels = arManoeuvreLabels(
      manoeuvreText: manoeuvre.text,
      manoeuvreDirection: manoeuvre.direction,
      distanceToManoeuvre: nav.distanceToManoeuvre,
      relativeBearingDeg: relative,
    );
    final label = labels.headline;
    final subLabel = labels.sub;

    return ValueListenableBuilder<bool>(
      valueListenable: _headingStale,
      builder: (context, stale, _) => ValueListenableBuilder<double>(
        valueListenable: _camElevation,
        builder: (context, elevation, _) => Transform.translate(
          offset: Offset(0, groundArrowDropPx(elevation)),
          child: ScaleTransition(
            scale: _pulseAnim,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drained of colour while the compass has nothing to say —
                // the arrow is still drawn (the corridor direction is
                // usually still roughly right) but it must not look as
                // authoritative as a live one.
                ColorFiltered(
                  colorFilter: stale
                      ? const ColorFilter.matrix(_greyscale)
                      : const ColorFilter.mode(
                          Colors.transparent, BlendMode.dst),
                  child: Transform(
                    // Lay the arrow on the floor instead of pasting it flat
                    // on the screen: yaw it by the relative bearing in its
                    // own plane, then tip it away from the viewer by however
                    // far the camera is aimed below the horizon. Perspective
                    // makes the far end converge, so it reads as painted on
                    // the corridor.
                    //
                    // This is a perceptual approximation, not a metric
                    // projection — without camera intrinsics and a real
                    // ground plane there is no true scale here. Only the tilt
                    // is sensor-driven; the arrow is not placed at a world
                    // point.
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, _groundPerspective)
                      ..rotateX(groundArrowTiltDeg(elevation) * pi / 180)
                      ..rotateZ(relative * pi / 180),
                    // Pivot at the tail — the end nearest the user's feet
                    // stays put while the head swings round, the way a decal
                    // on the floor would behave.
                    alignment: Alignment.bottomCenter,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CustomPaint(
                          size: const Size(48, 32),
                          painter: _ArrowHeadPainter(),
                        ),
                        Container(
                          width: 16,
                          height: 80,
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF1E88E5).withValues(alpha: 0.9),
                            borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(8)),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF1E88E5)
                                    .withValues(alpha: 0.6),
                                blurRadius: 20,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // The label stays square-on to the viewer — a billboard, not
                // part of the floor decal — so it is readable at any tilt.
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        subLabel,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                // Say WHY it went grey, and what fixes it. A silent grey
                // arrow would just look broken.
                if (stale) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.screen_rotation_alt,
                            color: Colors.white, size: 13),
                        SizedBox(width: 6),
                        Text(
                          'No compass — hold the phone upright',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloorChangeCard() {
    final seg = _nav!.currentSegment!;
    final up = seg.to.floor > seg.from.floor;
    final isLift = seg.kind == EdgeKind.elevator;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 40),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primaryNavy.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isLift ? Icons.elevator_outlined : Icons.stairs_outlined,
              color: Colors.white, size: 40),
          const SizedBox(height: 12),
          Text(
            'Take the ${isLift ? 'lift' : 'stairs'} ${up ? 'up' : 'down'}\nto ${_floorName(seg.to.floor)}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => _positioning!.confirmFloorChange(seg.to),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppTheme.primaryNavy,
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: const Text("I'm there"),
          ),
        ],
      ),
    );
  }

  Widget _buildArrivalCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 40),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primaryNavy.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_outline,
              color: AppTheme.success, size: 44),
          const SizedBox(height: 12),
          Text(
            'You have arrived at\n${widget.destination.name}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.destination.floorLabel,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6), fontSize: 12),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppTheme.primaryNavy,
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Widget _buildMinimap() {
    final pos = _positioning?.current;
    return Positioned(
      bottom: 32,
      left: 16,
      child: GestureDetector(
        // Tap = open the full-screen map. Long-press = debug walkthrough.
        onTap: _openMapView,
        onLongPress: _startSimulation,
        child: IndoorMinimap(
          graph: _graph!,
          floor: pos?.floor ?? _destinationNode!.floor,
          route: _nav?.route,
          position: pos,
        ),
      ),
    );
  }

  void _openMapView() {
    final nav = _nav;
    if (nav == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => IndoorMapView(
          graph: _graph!,
          route: nav.route,
          positioning: _positioning!,
        ),
      ),
    );
  }

  Widget _buildReanchorButton() {
    return Positioned(
      bottom: 32,
      right: 16,
      child: FloatingActionButton.extended(
        heroTag: 'reanchor',
        backgroundColor: AppTheme.primaryNavy.withValues(alpha: 0.9),
        foregroundColor: Colors.white,
        onPressed: _showStartPicker,
        icon: const Icon(Icons.my_location, size: 18),
        label: const Text('Set position', style: TextStyle(fontSize: 12)),
      ),
    );
  }

  /// "Lift only" pill — step-free routing. Rendered only where a lift
  /// exists (see BuildingGraph.hasAccessibleVerticalRoute), so it never
  /// appears as a control that can't succeed.
  Widget _buildStepFreeToggle() {
    const activeGreen = Color(0xFF26DE81); // same green as the lift badge
    return Positioned(
      top: 62,
      right: 16,
      child: GestureDetector(
        onTap: _toggleStepFree,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _stepFree
                ? activeGreen.withValues(alpha: 0.9)
                : Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _stepFree
                  ? Colors.white.withValues(alpha: 0.4)
                  : Colors.white.withValues(alpha: 0.15),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.elevator_outlined,
                size: 15,
                color: _stepFree
                    ? Colors.black87
                    : Colors.white.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 6),
              Text(
                'Lift only',
                style: TextStyle(
                  color: _stepFree
                      ? Colors.black87
                      : Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleStepFree() {
    final nav = _nav;
    if (nav == null) return;
    final wanted = !_stepFree;
    if (!nav.setAccessibleOnly(wanted)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(wanted
            ? 'No step-free route to this destination.'
            : 'No route to this destination.'),
      ));
      return;
    }
    _positioning!.route = nav.route;
    setState(() => _stepFree = wanted);
  }

  Widget _buildRerouteToast() {
    return Positioned(
      top: 70,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.warning.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            'Re-routing…',
            style: TextStyle(
                color: Colors.black87,
                fontSize: 12,
                fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  static String _floorName(int floor) {
    if (floor < 0) return 'Basement ${-floor}';
    if (floor == 0) return 'the Ground floor';
    return 'Level $floor';
  }
}

/// Bottom sheet listing anchor nodes (entrances, stairwells, QR points)
/// grouped by floor, so the user can tell the app where they are.
class _StartPickerSheet extends StatelessWidget {
  final List<IndoorNode> anchors;

  /// Pre-highlighted entry after an outdoor handoff — a guess, not a fact,
  /// so it is offered rather than applied.
  final IndoorNode? suggested;

  const _StartPickerSheet({required this.anchors, this.suggested});

  @override
  Widget build(BuildContext context) {
    final byFloor = <int, List<IndoorNode>>{};
    for (final a in anchors) {
      byFloor.putIfAbsent(a.floor, () => []).add(a);
    }
    final floors = byFloor.keys.toList()..sort();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Where are you now?',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary),
            ),
            const SizedBox(height: 4),
            const Text(
              'Pick the nearest labelled point, or scan a UM Nav QR code when available.',
              style:
                  TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (suggested != null) ...[
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        'SUGGESTED — you just walked in',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryBlue),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: AppTheme.primaryBlue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: AppTheme.primaryBlue.withValues(alpha: 0.4)),
                      ),
                      child: ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        minVerticalPadding: 10,
                        horizontalTitleGap: 14,
                        leading: AnchorThumb(
                            node: suggested!, tint: AppTheme.primaryBlue),
                        title: Text(suggested!.name ?? suggested!.id,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        trailing: const Icon(Icons.chevron_right,
                            color: AppTheme.primaryBlue),
                        onTap: () => Navigator.pop(context, suggested),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                  ],
                  for (final f in floors) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 6),
                      child: Text(
                        f < 0
                            ? 'Basement ${-f}'
                            : f == 0
                                ? 'Ground floor'
                                : 'Level $f',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary),
                      ),
                    ),
                    for (final a in byFloor[f]!)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          // Photos are 56 px squares — without breathing room
                          // they read as one strip rather than separate rows.
                          minVerticalPadding: 8,
                          horizontalTitleGap: 14,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          leading: AnchorThumb(node: a),
                          title: Text(a.name ?? a.id,
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                          onTap: () => Navigator.pop(context, a),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArrowHeadPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1E88E5).withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);

    final glowPaint = Paint()
      ..color = const Color(0xFF1E88E5).withValues(alpha: 0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawPath(path, glowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
