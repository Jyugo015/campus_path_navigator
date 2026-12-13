import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

/// Tilt-compensated compass heading for the direction the BACK CAMERA is
/// pointing — i.e. where the user is looking in AR.
///
/// The naive `atan2(mag.y, mag.x)` this replaces was wrong twice over:
///   1. It is only valid with the phone lying FLAT. In AR the phone is held
///      upright, where the device y-axis points at the sky, so that formula
///      reads the vertical component of the magnetic field and returns
///      something close to noise.
///   2. atan2(y, x) grows counter-clockwise from +x, while a compass bearing
///      grows clockwise from north — so turning right swung the arrow left.
///
/// This uses the standard eCompass construction (the same one behind
/// Android's SensorManager.getRotationMatrix): gravity and the magnetic
/// vector give an East-North-Up basis, and the camera axis (device -z) is
/// projected onto the horizontal plane.
class HeadingService {
  /// Low-pass factor for the raw sensor vectors. Lower = smoother, laggier.
  static const _alpha = 0.15;

  /// Discard samples while the phone is being shaken or is in free fall;
  /// gravity must dominate for the tilt compensation to hold.
  static const _minG = 6.0, _maxG = 13.0;

  /// Circular smoothing factor, shared by heading and elevation.
  static const _blendFactor = 0.25;

  final _controller = StreamController<double>.broadcast();
  final _elevationController = StreamController<double>.broadcast();
  StreamSubscription<AccelerometerEvent>? _accSub;
  StreamSubscription<MagnetometerEvent>? _magSub;

  _V? _acc, _mag;
  double? _heading; // smoothed, degrees, 0 = true north, clockwise
  double? _elevation; // smoothed, degrees, 0 = camera level with the horizon

  /// Smoothed true heading in degrees (0 = north, clockwise).
  Stream<double> get stream => _controller.stream;

  /// Latest heading, or null before the first usable sample.
  double? get current => _heading;

  /// How far above (+) or below (-) the horizon the back camera is aimed,
  /// in degrees: 0 with the phone upright, -90 lying flat screen-up.
  ///
  /// Needs gravity only, so unlike [stream] it keeps updating when the
  /// magnetic field is unusable — the ground-projected arrow should not
  /// freeze just because the compass has nothing to say.
  Stream<double> get elevationStream => _elevationController.stream;

  /// Latest camera elevation, or null before the first usable sample.
  double? get elevationDeg => _elevation;

  void start() {
    _accSub ??= accelerometerEventStream(
            samplingPeriod: SensorInterval.uiInterval)
        .listen((e) {
      _acc = _lowPass(_acc, _V(e.x, e.y, e.z));
      _emitElevation();
      _emit();
    });
    _magSub ??= magnetometerEventStream(
            samplingPeriod: SensorInterval.uiInterval)
        .listen((e) {
      _mag = _lowPass(_mag, _V(e.x, e.y, e.z));
      _emit();
    });
  }

  Future<void> dispose() async {
    await _accSub?.cancel();
    await _magSub?.cancel();
    _accSub = null;
    _magSub = null;
    await _controller.close();
    await _elevationController.close();
  }

  static _V _lowPass(_V? prev, _V next) =>
      prev == null ? next : prev + (next - prev) * _alpha;

  /// Elevation of the back-camera axis (device -z) above the horizon.
  ///
  /// With the phone upright the accelerometer reads gravity along +y, so the
  /// "up" axis is (0,1,0), the camera axis has no vertical component and the
  /// elevation is 0. Lay the phone flat screen-up and up becomes (0,0,1),
  /// putting the camera at -90 — aimed straight at the floor.
  void _emitElevation() {
    final a = _acc;
    if (a == null) return;
    final g = a.length;
    if (g < _minG || g > _maxG) return; // shaking / free fall
    final up = a / g;
    final deg = asin((-up.z).clamp(-1.0, 1.0)) * 180 / pi;
    _elevation = _elevation == null
        ? deg
        : _elevation! + (deg - _elevation!) * _blendFactor;
    _elevationController.add(_elevation!);
  }

  void _emit() {
    final a = _acc, m = _mag;
    if (a == null || m == null) return;
    final g = a.length;
    if (g < _minG || g > _maxG) return; // shaking / free fall
    if (m.length < 1e-6) return;

    // East-North-Up basis in device coordinates.
    final up = a / g; // accelerometer at rest points "up" in device frame
    final east = m.cross(up);
    if (east.length < 1e-6) return; // phone aimed straight along the field
    final e = east / east.length;
    final n = up.cross(e);

    // Back camera looks along device -z. Its world components are the dot
    // products with the basis vectors; the horizontal pair gives the bearing.
    final camEast = -e.z;
    final camNorth = -n.z;
    // Lay the phone flat and the camera points at the floor — its compass
    // direction is undefined, and near-flat it is wildly noisy. Hold the phone
    // up (as you would for AR) for a usable heading.
    if (sqrt(camEast * camEast + camNorth * camNorth) < 0.17) return; // ~10 deg

    final deg = (atan2(camEast, camNorth) * 180 / pi + 360) % 360;
    _heading = _heading == null ? deg : _blend(_heading!, deg);
    _controller.add(_heading!);
  }

  /// Circular smoothing — a plain average would swing the long way round 0.
  static double _blend(double prev, double next) {
    var delta = (next - prev + 540) % 360 - 180;
    return (prev + delta * _blendFactor + 360) % 360;
  }
}

class _V {
  final double x, y, z;
  const _V(this.x, this.y, this.z);

  double get length => sqrt(x * x + y * y + z * z);
  _V operator +(_V o) => _V(x + o.x, y + o.y, z + o.z);
  _V operator -(_V o) => _V(x - o.x, y - o.y, z - o.z);
  _V operator *(double s) => _V(x * s, y * s, z * s);
  _V operator /(double s) => _V(x / s, y / s, z / s);
  _V cross(_V o) => _V(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x,
      );
}
