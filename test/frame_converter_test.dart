import 'dart:typed_data';

import 'package:decor_lens/services/frame_converter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A 4x4 BGRA frame whose top-left pixel is pure red, the rest black.
  FramePlane bgraFrame() {
    final bytes = Uint8List(4 * 4 * 4);
    bytes[2] = 255; // R of pixel (0, 0)
    return FramePlane(bytes: bytes, bytesPerRow: 16, bytesPerPixel: 4);
  }

  int redIndex(Float32List out, int size) {
    for (var i = 0; i < size * size; i++) {
      if (out[i * 3] > 0.5) return i;
    }
    return -1;
  }

  Float32List convert(int rotation) => frameToModelInput(
    width: 4,
    height: 4,
    planes: [bgraFrame()],
    format: FrameFormat.bgra8888,
    rotation: rotation,
    size: 4,
  );

  test(
    'no rotation keeps the corner',
    () => expect(redIndex(convert(0), 4), 0),
  );
  test(
    '90 degrees moves top-left to top-right',
    () => expect(redIndex(convert(90), 4), 3),
  );
  test(
    '180 degrees moves top-left to bottom-right',
    () => expect(redIndex(convert(180), 4), 15),
  );
  test(
    '270 degrees moves top-left to bottom-left',
    () => expect(redIndex(convert(270), 4), 12),
  );

  test('converts YUV with padded rows to RGB', () {
    // 4x2 frame, rows padded to 6 bytes. Mid-grey luma, neutral chroma.
    final y = Uint8List(12)..fillRange(0, 12, 128);
    final u = Uint8List(6)..fillRange(0, 6, 128);
    final v = Uint8List(6)..fillRange(0, 6, 128);
    final out = frameToModelInput(
      width: 4,
      height: 2,
      planes: [
        FramePlane(bytes: y, bytesPerRow: 6, bytesPerPixel: 1),
        FramePlane(bytes: u, bytesPerRow: 6, bytesPerPixel: 2),
        FramePlane(bytes: v, bytesPerRow: 6, bytesPerPixel: 2),
      ],
      format: FrameFormat.yuv420,
      rotation: 90,
      size: 2,
    );
    expect(out.length, 12);
    for (final value in out) {
      expect(value, closeTo(128 / 255, 0.01));
    }
  });
}
