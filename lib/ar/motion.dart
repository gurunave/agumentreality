import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Distance from the lens to the screen plane, as a fraction of the screen
/// height. It converts "the phone turned by this angle" into "the picture
/// moved by this many pixels". Raise it if labels trail behind the object
/// when the phone turns, lower it if they overshoot.
const double kFocalFactor = 0.75;

/// Follows how the phone turns (using its gyroscope) so that things drawn
/// over the camera can stay on the object they were placed on.
///
/// This tracks rotation only. Walking sideways is not compensated.
class MotionTracker extends ChangeNotifier {
  MotionTracker({this.useSensor = true});

  final bool useSensor;
  StreamSubscription<GyroscopeEvent>? _subscription;
  DateTime? _lastEvent;

  /// How far the scene has moved on screen, in radians, since [reset].
  double panX = 0;
  double panY = 0;
  double roll = 0;

  bool _enabled = true;
  bool get enabled => _enabled;
  set enabled(bool value) {
    _enabled = value;
    reset();
  }

  void start() {
    if (!useSensor || _subscription != null) return;
    _subscription =
        gyroscopeEventStream(
          samplingPeriod: SensorInterval.gameInterval,
        ).listen(
          (event) {
            final last = _lastEvent;
            _lastEvent = event.timestamp;
            if (last == null) return;
            final dt = event.timestamp.difference(last).inMicroseconds / 1e6;
            if (dt <= 0 || dt > 0.25) return;
            applyRotation(event.x, event.y, event.z, dt);
          },
          onError: (Object _) {},
          cancelOnError: true,
        );
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _lastEvent = null;
  }

  /// Applies angular speeds (radians per second, phone axes: x to the right,
  /// y to the top, z out of the screen) over [dt] seconds.
  void applyRotation(double x, double y, double z, double dt) {
    if (!_enabled) return;
    // Turning the phone left (positive y) slides the scene right on screen;
    // tilting it up (positive x) slides the scene down; rolling it
    // anticlockwise (positive z) turns the scene clockwise.
    panX += y * dt;
    panY += x * dt;
    roll += z * dt;
    notifyListeners();
  }

  void reset() {
    panX = 0;
    panY = 0;
    roll = 0;
    notifyListeners();
  }

  Offset shiftFor(Size size) =>
      Offset(panX, panY) * (size.height * kFocalFactor);

  /// Where a point fixed in the scene is on screen now.
  Offset toScreen(Offset world, Size size) {
    final c = size.center(Offset.zero);
    final v = world - c;
    final cosR = math.cos(roll), sinR = math.sin(roll);
    return Offset(v.dx * cosR - v.dy * sinR, v.dx * sinR + v.dy * cosR) +
        c +
        shiftFor(size);
  }

  /// The inverse of [toScreen]: the scene point under a screen point.
  Offset toWorld(Offset screen, Size size) {
    final c = size.center(Offset.zero);
    final v = screen - c - shiftFor(size);
    final cosR = math.cos(-roll), sinR = math.sin(-roll);
    return Offset(v.dx * cosR - v.dy * sinR, v.dx * sinR + v.dy * cosR) + c;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

/// Moves its child with the scene, so it appears attached to the object.
class WorldLayer extends StatelessWidget {
  const WorldLayer({
    super.key,
    required this.tracker,
    required this.child,
    this.depth = 1,
  });

  final MotionTracker tracker;
  final Widget child;

  /// 1 follows the object exactly; smaller values lag behind, which reads
  /// as being nearer to the viewer.
  final double depth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return ListenableBuilder(
          listenable: tracker,
          child: child,
          builder: (context, child) {
            final shift = tracker.shiftFor(size) * depth;
            return Transform.translate(
              offset: shift,
              child: Transform.rotate(
                angle: tracker.roll * depth,
                child: child,
              ),
            );
          },
        );
      },
    );
  }
}
