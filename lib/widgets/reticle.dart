import 'package:material_ui/material_ui.dart';

/// The square area the app looks at, centred on the screen.
Rect reticleRect(Size size) => Rect.fromCenter(
  center: size.center(Offset.zero),
  width: size.shortestSide * 0.78,
  height: size.shortestSide * 0.78,
);

/// Corner brackets marking the square area the app looks at.
class Reticle extends StatelessWidget {
  const Reticle({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide * 0.78;
        return Center(
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: color),
            duration: const Duration(milliseconds: 250),
            builder: (context, value, _) => CustomPaint(
              size: Size.square(side),
              painter: _ReticlePainter(value ?? color),
            ),
          ),
        );
      },
    );
  }
}

class _ReticlePainter extends CustomPainter {
  _ReticlePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const arm = 34.0;
    const r = 18.0;
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, arm)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(arm, 0)
      ..moveTo(w - arm, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, arm)
      ..moveTo(w, h - arm)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(w - arm, h)
      ..moveTo(arm, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, h - arm);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ReticlePainter oldDelegate) => oldDelegate.color != color;
}
