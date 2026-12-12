import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Small drawn objects used by the AR effects: raw materials for the
/// "how it was made" story and ornaments for decorating.
enum Glyph {
  bottle,
  cup,
  paper,
  box,
  cloth,
  can,
  scrap,
  star,
  bauble,
  gift,
  bell,
  snowman,
  candy,
}

const List<Glyph> kOrnaments = [
  Glyph.star,
  Glyph.bauble,
  Glyph.gift,
  Glyph.bell,
  Glyph.snowman,
  Glyph.candy,
];

/// Picks a raw-material drawing from the material's name.
Glyph glyphForMaterial(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['bottle', 'plastic'])) return Glyph.bottle;
  if (has(['cup', 'glass', 'tumbler'])) return Glyph.cup;
  if (has(['newspaper', 'paper', 'printout', 'magazine', 'book'])) {
    return Glyph.paper;
  }
  if (has(['cardboard', 'carton', 'box', 'board'])) return Glyph.box;
  if (has([
    'cloth',
    'scarf',
    'fabric',
    'sock',
    'shirt',
    'ribbon',
    'wool',
    'jute',
    'cotton',
    'thread',
  ])) {
    return Glyph.cloth;
  }
  if (has(['can', 'tin', 'metal', 'foil', 'cap', 'lid'])) return Glyph.can;
  return Glyph.scrap;
}

Path _starPath(double outer, double inner, int points) {
  final path = Path();
  for (var i = 0; i < points * 2; i++) {
    final r = i.isEven ? outer : inner;
    final a = -math.pi / 2 + i * math.pi / points;
    final p = Offset(math.cos(a) * r, math.sin(a) * r);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}

/// Draws [glyph] centred on [centre], fitting a [size] x [size] box.
void paintGlyph(
  Canvas canvas,
  Glyph glyph,
  Offset centre,
  double size, {
  double rotation = 0,
}) {
  if (size <= 0.5) return;
  canvas.save();
  canvas.translate(centre.dx, centre.dy);
  canvas.rotate(rotation);
  canvas.scale(size);
  // Everything below is drawn in a box from -0.5 to 0.5.
  Paint fill(int color) => Paint()..color = Color(color);
  Paint line(int color, [double width = 0.05]) => Paint()
    ..color = Color(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;
  RRect box(double l, double t, double r, double b, double radius) =>
      RRect.fromLTRBR(l, t, r, b, Radius.circular(radius));

  switch (glyph) {
    case Glyph.bottle:
      canvas.drawRRect(box(-0.2, -0.2, 0.2, 0.5, 0.1), fill(0xFF2F8F4E));
      canvas.drawRRect(box(-0.09, -0.4, 0.09, -0.15, 0.03), fill(0xFF2F8F4E));
      canvas.drawRect(
        const Rect.fromLTRB(-0.11, -0.5, 0.11, -0.4),
        fill(0xFFE9E3D2),
      );
      canvas.drawRect(
        const Rect.fromLTRB(-0.2, 0.02, 0.2, 0.26),
        fill(0xFFBFE3C9),
      );
    case Glyph.cup:
      canvas.drawPath(
        Path()
          ..moveTo(-0.3, -0.4)
          ..lineTo(0.3, -0.4)
          ..lineTo(0.2, 0.45)
          ..lineTo(-0.2, 0.45)
          ..close(),
        fill(0xFFF6F4EE),
      );
      canvas.drawRRect(box(-0.34, -0.47, 0.34, -0.36, 0.05), fill(0xFFD9D4CA));
      canvas.drawRect(
        const Rect.fromLTRB(-0.27, -0.12, 0.27, 0.12),
        fill(0xFFC98B5A),
      );
    case Glyph.paper:
      canvas.drawRRect(box(-0.36, -0.44, 0.36, 0.44, 0.04), fill(0xFFF3EFE4));
      canvas.drawRect(
        const Rect.fromLTRB(-0.27, -0.34, 0.27, -0.2),
        fill(0xFF4A4A4A),
      );
      for (var i = 0; i < 4; i++) {
        final y = -0.08 + i * 0.12;
        canvas.drawLine(
          Offset(-0.27, y),
          Offset(0.27, y),
          line(0xFF9A958A, 0.035),
        );
      }
    case Glyph.box:
      canvas.drawRRect(box(-0.42, -0.22, 0.42, 0.42, 0.04), fill(0xFFC49A6C));
      canvas.drawPath(
        Path()
          ..moveTo(-0.42, -0.22)
          ..lineTo(-0.3, -0.42)
          ..lineTo(0.3, -0.42)
          ..lineTo(0.42, -0.22)
          ..close(),
        fill(0xFFA97F52),
      );
      canvas.drawRect(
        const Rect.fromLTRB(-0.06, -0.42, 0.06, 0.1),
        fill(0xFFE8D8B8),
      );
    case Glyph.cloth:
      canvas.drawRRect(box(-0.42, -0.3, 0.42, -0.02, 0.14), fill(0xFFC73A2E));
      canvas.drawRRect(box(0.06, -0.1, 0.3, 0.44, 0.04), fill(0xFFC73A2E));
      for (var i = 0; i < 3; i++) {
        final x = 0.11 + i * 0.07;
        canvas.drawLine(
          Offset(x, 0.34),
          Offset(x, 0.47),
          line(0xFFF3EFE4, 0.03),
        );
      }
    case Glyph.can:
      canvas.drawRRect(box(-0.26, -0.42, 0.26, 0.42, 0.08), fill(0xFFB8BEC4));
      canvas.drawRect(
        const Rect.fromLTRB(-0.26, -0.16, 0.26, 0.2),
        fill(0xFFD9534A),
      );
      canvas.drawLine(
        const Offset(-0.26, -0.3),
        const Offset(0.26, -0.3),
        line(0xFF8D949B, 0.03),
      );
    case Glyph.scrap:
      canvas.drawCircle(Offset.zero, 0.42, fill(0xFF3E8E5A));
      canvas.drawArc(
        const Rect.fromLTRB(-0.22, -0.22, 0.22, 0.22),
        0.4,
        4.6,
        false,
        line(0xFFFFFFFF, 0.08),
      );
      canvas.drawPath(
        Path()
          ..moveTo(0.1, -0.02)
          ..lineTo(0.32, 0.02)
          ..lineTo(0.2, 0.22)
          ..close(),
        fill(0xFFFFFFFF),
      );
    case Glyph.star:
      canvas.drawPath(_starPath(0.5, 0.21, 5), fill(0xFFE9B92F));
      canvas.drawPath(_starPath(0.26, 0.11, 5), fill(0xFFF8DC7A));
    case Glyph.bauble:
      canvas.drawRect(
        const Rect.fromLTRB(-0.08, -0.5, 0.08, -0.36),
        fill(0xFFC9A227),
      );
      canvas.drawCircle(const Offset(0, 0.06), 0.42, fill(0xFFC73A2E));
      canvas.drawArc(
        const Rect.fromLTRB(-0.3, -0.24, 0.3, 0.36),
        3.5,
        0.9,
        false,
        line(0xFFF4B6AF, 0.06),
      );
      canvas.drawLine(
        const Offset(-0.4, 0.1),
        const Offset(0.4, 0.1),
        line(0xFFF3D36B, 0.05),
      );
    case Glyph.gift:
      canvas.drawRRect(box(-0.4, -0.14, 0.4, 0.46, 0.05), fill(0xFF1E7A46));
      canvas.drawRRect(box(-0.46, -0.3, 0.46, -0.1, 0.04), fill(0xFF27965A));
      canvas.drawRect(
        const Rect.fromLTRB(-0.07, -0.3, 0.07, 0.46),
        fill(0xFFE9B92F),
      );
      canvas.drawCircle(
        const Offset(-0.12, -0.38),
        0.11,
        line(0xFFE9B92F, 0.06),
      );
      canvas.drawCircle(
        const Offset(0.12, -0.38),
        0.11,
        line(0xFFE9B92F, 0.06),
      );
    case Glyph.bell:
      canvas.drawPath(
        Path()
          ..moveTo(-0.42, 0.28)
          ..quadraticBezierTo(-0.26, 0.12, -0.26, -0.1)
          ..quadraticBezierTo(-0.26, -0.42, 0, -0.42)
          ..quadraticBezierTo(0.26, -0.42, 0.26, -0.1)
          ..quadraticBezierTo(0.26, 0.12, 0.42, 0.28)
          ..close(),
        fill(0xFFE2B93B),
      );
      canvas.drawCircle(const Offset(0, 0.36), 0.1, fill(0xFFB98E1F));
      canvas.drawCircle(const Offset(0, -0.44), 0.07, fill(0xFFB98E1F));
    case Glyph.snowman:
      canvas.drawCircle(const Offset(0, 0.2), 0.3, fill(0xFFFFFFFF));
      canvas.drawCircle(const Offset(0, -0.2), 0.2, fill(0xFFFFFFFF));
      canvas.drawRect(
        const Rect.fromLTRB(-0.14, -0.5, 0.14, -0.34),
        fill(0xFF2A2A2A),
      );
      canvas.drawRect(
        const Rect.fromLTRB(-0.22, -0.37, 0.22, -0.32),
        fill(0xFF2A2A2A),
      );
      canvas.drawCircle(const Offset(-0.07, -0.22), 0.025, fill(0xFF2A2A2A));
      canvas.drawCircle(const Offset(0.07, -0.22), 0.025, fill(0xFF2A2A2A));
      canvas.drawRRect(box(-0.2, -0.06, 0.2, 0.01, 0.03), fill(0xFFC73A2E));
    case Glyph.candy:
      final stick = Path()
        ..moveTo(-0.14, 0.46)
        ..lineTo(-0.14, -0.18)
        ..quadraticBezierTo(-0.14, -0.42, 0.08, -0.42)
        ..quadraticBezierTo(0.3, -0.42, 0.3, -0.16);
      canvas.drawPath(stick, line(0xFFC73A2E, 0.16));
      // White stripes over the red.
      for (var i = 0; i < 4; i++) {
        final y = 0.36 - i * 0.18;
        canvas.drawLine(
          Offset(-0.21, y),
          Offset(-0.07, y - 0.08),
          line(0xFFFFFFFF, 0.06),
        );
      }
  }
  canvas.restore();
}

/// A four-pointed twinkle.
void paintSparkle(Canvas canvas, Offset centre, double radius, Color color) {
  if (radius <= 0.3) return;
  canvas.save();
  canvas.translate(centre.dx, centre.dy);
  canvas.drawPath(_starPath(radius, radius * 0.28, 4), Paint()..color = color);
  canvas.restore();
}

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 36});

  final Glyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph));
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph);

  final Glyph glyph;

  @override
  void paint(Canvas canvas, Size size) =>
      paintGlyph(canvas, glyph, size.center(Offset.zero), size.shortestSide);

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) => oldDelegate.glyph != glyph;
}
