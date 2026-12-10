import 'dart:ui';

import 'package:decor_lens/ar/ar_scene.dart';
import 'package:decor_lens/ar/glyphs.dart';
import 'package:decor_lens/ar/motion.dart';
import 'package:decor_lens/models/decoration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(360, 780);

  test(
    'turning the phone left slides the scene right, tilting up slides it down',
    () {
      final t = MotionTracker(useSensor: false);
      t.applyRotation(0, 0.5, 0, 0.2);
      expect(t.toScreen(const Offset(100, 100), size).dx, greaterThan(100));
      t.reset();
      t.applyRotation(0.5, 0, 0, 0.2);
      expect(t.toScreen(const Offset(100, 100), size).dy, greaterThan(100));
    },
  );

  test('toWorld undoes toScreen', () {
    final t = MotionTracker(useSensor: false)
      ..applyRotation(0.3, -0.2, 0.4, 0.5);
    const p = Offset(42, 300);
    final back = t.toWorld(t.toScreen(p, size), size);
    expect(back.dx, closeTo(p.dx, 1e-6));
    expect(back.dy, closeTo(p.dy, 1e-6));
  });

  test('a switched-off tracker does not move', () {
    final t = MotionTracker(useSensor: false)..enabled = false;
    t.applyRotation(1, 1, 1, 1);
    expect(t.toScreen(const Offset(10, 10), size), const Offset(10, 10));
  });

  test('material names map to drawings and pins survive JSON', () {
    expect(glyphForMaterial('Used paper cups'), Glyph.cup);
    expect(glyphForMaterial('Plastic bottles'), Glyph.bottle);
    expect(glyphForMaterial('Delivery box cardboard'), Glyph.box);
    expect(glyphForMaterial('Mystery'), Glyph.scrap);
    const m = MaterialItem(name: 'x', recycled: true, pin: Offset(0.25, 0.75));
    expect(MaterialItem.fromJson(m.toJson()).pin, const Offset(0.25, 0.75));
    final pin = defaultPin(0, 4);
    expect(pin.dx, inInclusiveRange(0, 1));
    expect(pin.dy, inInclusiveRange(0, 1));
  });
}
