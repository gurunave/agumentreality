import 'dart:typed_data';

import '../config.dart';

enum FrameFormat { yuv420, bgra8888 }

class FramePlane {
  const FramePlane({
    required this.bytes,
    required this.bytesPerRow,
    this.bytesPerPixel,
  });

  final Uint8List bytes;
  final int bytesPerRow;
  final int? bytesPerPixel;
}

/// Turns a raw camera frame into the model input: the centre square of the
/// frame, turned upright, scaled to [size] x [size], RGB in the range 0 to 1.
///
/// [rotation] is how many degrees the frame must be turned clockwise to be
/// upright (the camera's sensor orientation when the phone is held upright).
Float32List frameToModelInput({
  required int width,
  required int height,
  required List<FramePlane> planes,
  required FrameFormat format,
  required int rotation,
  int size = kModelInputSize,
}) {
  final out = Float32List(size * size * 3);
  final side = width < height ? width : height;
  final x0 = (width - side) ~/ 2;
  final y0 = (height - side) ~/ 2;
  final turn = ((rotation % 360) + 360) % 360;

  final yPlane = planes[0];
  final uPlane = format == FrameFormat.yuv420 ? planes[1] : null;
  final vPlane = format == FrameFormat.yuv420 ? planes[2] : null;
  final uvStep = uPlane?.bytesPerPixel ?? 1;
  final bgraStep = yPlane.bytesPerPixel ?? 4;

  var o = 0;
  for (var oy = 0; oy < size; oy++) {
    for (var ox = 0; ox < size; ox++) {
      // Position inside the upright square, then mapped back to the frame.
      int cx, cy;
      switch (turn) {
        case 90:
          cx = oy;
          cy = size - 1 - ox;
        case 180:
          cx = size - 1 - ox;
          cy = size - 1 - oy;
        case 270:
          cx = size - 1 - oy;
          cy = ox;
        default:
          cx = ox;
          cy = oy;
      }
      final sx = x0 + (cx * side) ~/ size;
      final sy = y0 + (cy * side) ~/ size;

      double r, g, b;
      if (format == FrameFormat.yuv420) {
        final y = yPlane.bytes[sy * yPlane.bytesPerRow + sx];
        final uvIndex = (sy >> 1) * uPlane!.bytesPerRow + (sx >> 1) * uvStep;
        final u = uPlane.bytes[uvIndex] - 128;
        final v = vPlane!.bytes[uvIndex] - 128;
        r = y + 1.402 * v;
        g = y - 0.344136 * u - 0.714136 * v;
        b = y + 1.772 * u;
      } else {
        final i = sy * yPlane.bytesPerRow + sx * bgraStep;
        b = yPlane.bytes[i].toDouble();
        g = yPlane.bytes[i + 1].toDouble();
        r = yPlane.bytes[i + 2].toDouble();
      }
      out[o++] = r.clamp(0, 255) / 255;
      out[o++] = g.clamp(0, 255) / 255;
      out[o++] = b.clamp(0, 255) / 255;
    }
  }
  return out;
}
