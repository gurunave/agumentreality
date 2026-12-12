import 'package:decor_lens/widgets/camera_feed.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('camera frames are turned upright for how the device is held', () {
    // A back camera mounted at 90 degrees, as on most Android devices.
    expect(frameRotation(90, DeviceOrientation.portraitUp), 90);
    expect(frameRotation(90, DeviceOrientation.landscapeLeft), 0);
    expect(frameRotation(90, DeviceOrientation.landscapeRight), 180);
    expect(frameRotation(90, null), 90);
    // Some tablets mount the sensor at 0 degrees.
    expect(frameRotation(0, DeviceOrientation.landscapeLeft), 270);
  });
}
