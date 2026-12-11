import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../models/decoration.dart';
import '../theme.dart';
import '../widgets/reticle.dart';
import 'glyphs.dart';
import 'models3d.dart';
import 'motion.dart';

/// An ornament a visitor placed on the camera view.
class Sticker {
  const Sticker({
    required this.model,
    required this.position,
    this.size = 64,
    this.rotation = 0,
  });

  /// Id of an [Ornament3d].
  final String model;

  /// Position in the scene (see [MotionTracker.toWorld]).
  final Offset position;
  final double size;
  final double rotation;

  Sticker copyWith({Offset? position, double? size, double? rotation}) =>
      Sticker(
        model: model,
        position: position ?? this.position,
        size: size ?? this.size,
        rotation: rotation ?? this.rotation,
      );
}

/// Where a material's label points when nobody has placed it by hand:
/// evenly around a ring inside the aiming frame.
Offset defaultPin(int index, int count) {
  final angle = -math.pi / 2 + (index + 0.5) * 2 * math.pi / math.max(count, 1);
  return Offset(0.5 + 0.34 * math.cos(angle), 0.5 + 0.34 * math.sin(angle));
}

const double kStorySeconds = 6.5;

/// Everything drawn over the camera for the AR effects: snow, sparkles,
/// floating material labels, the eco bubble, the "how it was made" story
/// and placed ornaments.
class ArScene extends StatefulWidget {
  const ArScene({
    super.key,
    required this.tracker,
    this.decoration,
    this.stickers = const [],
    this.selectedSticker,
    this.reactTrigger = 0,
    this.reactSticker,
    this.speech,
    this.storyTrigger = 0,
    this.onStoryDone,
  });

  final MotionTracker tracker;

  /// The recognised decoration, or null while nothing is recognised.
  final Decor? decoration;
  final List<Sticker> stickers;

  /// Index of the ornament being adjusted, shown with a ring.
  final int? selectedSticker;

  /// Increase [reactTrigger] to make ornament [reactSticker] jump and say
  /// [speech].
  final int reactTrigger;
  final int? reactSticker;
  final String? speech;

  /// Increase this to play the "how it was made" story.
  final int storyTrigger;
  final VoidCallback? onStoryDone;

  @override
  State<ArScene> createState() => _ArSceneState();
}

class _ArSceneState extends State<ArScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  double _appearedAt = 0;
  double? _storyAt;
  int _playedTrigger = 0;
  double? _reactAt;

  @override
  void initState() {
    super.initState();
    OrnamentArt.load();
    _ticker = createTicker((elapsed) {
      _time.value = elapsed.inMicroseconds / 1e6;
      final storyAt = _storyAt;
      if (storyAt != null && _time.value - storyAt > kStorySeconds) {
        _storyAt = null;
        widget.onStoryDone?.call();
      }
    })..start();
  }

  @override
  void didUpdateWidget(ArScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.decoration?.id != oldWidget.decoration?.id) {
      _appearedAt = _time.value;
      _storyAt = null;
    }
    if (widget.reactTrigger != oldWidget.reactTrigger) {
      _reactAt = _time.value;
    }
    if (widget.storyTrigger != _playedTrigger && widget.decoration != null) {
      _playedTrigger = widget.storyTrigger;
      _storyAt = _time.value;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final frame = reticleRect(size);
        return ValueListenableBuilder<double>(
          valueListenable: _time,
          builder: (context, time, _) {
            final decoration = widget.decoration;
            final age = time - _appearedAt;
            final storyAt = _storyAt;
            final story = storyAt == null
                ? null
                : ((time - storyAt) / kStorySeconds).clamp(0.0, 1.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (decoration != null)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _SnowPainter(
                        time: time,
                        intensity: (age / 0.8).clamp(0.0, 1.0),
                        tracker: widget.tracker,
                      ),
                    ),
                  ),
                WorldLayer(
                  tracker: widget.tracker,
                  child: Stack(
                    clipBehavior: Clip.none,
                    fit: StackFit.expand,
                    children: [
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _EffectsPainter(
                            time: time,
                            age: decoration == null ? null : age,
                            story: story,
                            frame: frame,
                            decoration: decoration,
                            stickers: widget.stickers,
                            selectedSticker: widget.selectedSticker,
                            reactSticker: widget.reactSticker,
                            reactAge: _reactAt == null
                                ? null
                                : time - _reactAt!,
                            speech: widget.speech,
                          ),
                        ),
                      ),
                      if (decoration != null && story == null) ...[
                        ..._labels(decoration, frame, size, age, time),
                        _EcoBubble(
                          decoration: decoration,
                          frame: frame,
                          age: age,
                          time: time,
                        ),
                      ],
                      if (decoration != null && story != null)
                        _StoryCaption(
                          decoration: decoration,
                          frame: frame,
                          story: story,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<Widget> _labels(
    Decor decoration,
    Rect frame,
    Size size,
    double age,
    double time,
  ) {
    final materials = decoration.materials;
    return [
      for (var i = 0; i < materials.length; i++)
        () {
          final pin = materials[i].pin ?? defaultPin(i, materials.length);
          final anchor =
              frame.topLeft +
              Offset(pin.dx * frame.width, pin.dy * frame.height);
          final centre =
              labelCentre(anchor, frame, size) +
              Offset(0, math.sin(time * 1.6 + i) * 3);
          final appear = Curves.easeOutBack.transform(
            ((age - 0.15 - i * 0.12) / 0.4).clamp(0.0, 1.0),
          );
          return Positioned(
            left: centre.dx,
            top: centre.dy,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: Transform.scale(
                scale: appear,
                child: MaterialLabel(material: materials[i]),
              ),
            ),
          );
        }(),
    ];
  }
}

/// Where a label sits for a given anchor point: pushed outwards from the
/// middle of the frame and kept on screen.
Offset labelCentre(Offset anchor, Rect frame, Size size) {
  var direction = anchor - frame.center;
  direction = direction.distance < 1
      ? const Offset(0, -1)
      : direction / direction.distance;
  final centre = anchor + direction * 44;
  return Offset(centre.dx.clamp(76.0, size.width - 76.0), centre.dy);
}

class MaterialLabel extends StatelessWidget {
  const MaterialLabel({super.key, required this.material});

  final MaterialItem material;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 150),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: material.recycled ? kPine : kCream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (material.recycled) ...[
            const Icon(Icons.recycling, size: 14, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              material.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: material.recycled ? Colors.white : kInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The headline number floating above the decoration.
class _EcoBubble extends StatelessWidget {
  const _EcoBubble({
    required this.decoration,
    required this.frame,
    required this.age,
    required this.time,
  });

  final Decor decoration;
  final Rect frame;
  final double age;
  final double time;

  @override
  Widget build(BuildContext context) {
    final total = decoration.materials.length;
    final custom = decoration.impactValue;
    if (custom == null && total == 0) return const SizedBox.shrink();
    final target = custom ?? (decoration.recycledCount * 100 / total).round();
    final label = custom != null
        ? decoration.impactLabel
        : 'recycled or reused';
    final count = Curves.easeOutCubic.transform(
      ((age - 0.3) / 1.2).clamp(0.0, 1.0),
    );
    final shown = (target * count).round();
    final appear = Curves.easeOutBack.transform((age / 0.45).clamp(0.0, 1.0));
    return Positioned(
      left: frame.center.dx,
      top: frame.top - 62 + math.sin(time * 1.3) * 4,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Transform.scale(
          scale: appear,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: kCream,
                  border: Border.all(color: kGold, width: 4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  custom != null ? '$shown' : '$shown%',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: kPine,
                  ),
                ),
              ),
              if (label.isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  constraints: const BoxConstraints(maxWidth: 190),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StoryCaption extends StatelessWidget {
  const _StoryCaption({
    required this.decoration,
    required this.frame,
    required this.story,
  });

  final Decor decoration;
  final Rect frame;
  final double story;

  @override
  Widget build(BuildContext context) {
    final sources = storyMaterials(decoration).map((m) => m.name).toList();
    final String title;
    final String body;
    if (story < 0.48) {
      title = 'It started as waste';
      body = sources.join(', ');
    } else if (story < 0.86) {
      title = 'Coming together…';
      body = decoration.team.isEmpty ? '' : 'Built by ${decoration.team}';
    } else {
      title = decoration.name;
      body = 'Made from what would have been thrown away';
    }
    return Positioned(
      left: 24,
      right: 24,
      top: frame.top - 96,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (body.isNotEmpty)
                Text(
                  body,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The materials the story shows: the recycled ones, or all of them when
/// none is marked recycled.
List<MaterialItem> storyMaterials(Decor decoration) {
  final recycled = decoration.materials.where((m) => m.recycled).toList();
  return recycled.isEmpty ? decoration.materials : recycled;
}

double _hash(int n, int salt) {
  final x = math.sin(n * 127.1 + salt * 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

class _SnowPainter extends CustomPainter {
  _SnowPainter({
    required this.time,
    required this.intensity,
    required this.tracker,
  });

  final double time;
  final double intensity;
  final MotionTracker tracker;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0) return;
    final shift = tracker.shiftFor(size);
    for (var i = 0; i < 70; i++) {
      // depth 0 is far away, 1 is close to the lens.
      final depth = _hash(i, 1);
      final speed = 28 + depth * 70;
      final radius = 1.2 + depth * 3.2;
      final sway = math.sin(time * (0.6 + _hash(i, 2)) + i) * (6 + depth * 10);
      // Far flakes move with the scene, near flakes barely do.
      final x =
          (_hash(i, 3) * size.width + sway + shift.dx * (1 - depth)) %
          size.width;
      final y =
          (_hash(i, 4) * size.height + time * speed + shift.dy * (1 - depth)) %
              (size.height + 20) -
          10;
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()
          ..color = Colors.white.withValues(
            alpha: (0.45 + depth * 0.45) * intensity,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter oldDelegate) => true;
}

void _paintBurst(
  Canvas canvas,
  Offset origin,
  double progress,
  int seed, {
  double reach = 150,
}) {
  if (progress <= 0 || progress >= 1) return;
  final eased = Curves.easeOutCubic.transform(progress);
  for (var i = 0; i < 18; i++) {
    final angle = i * 2 * math.pi / 18 + _hash(i, seed) * 0.5;
    final distance = reach * (0.45 + _hash(i, seed + 1) * 0.55) * eased;
    final p = origin + Offset(math.cos(angle), math.sin(angle)) * distance;
    final color = i.isEven ? const Color(0xFFF8DC7A) : Colors.white;
    paintSparkle(
      canvas,
      p,
      (5 + _hash(i, seed + 2) * 7) * (1 - progress),
      color,
    );
  }
}

class _EffectsPainter extends CustomPainter {
  _EffectsPainter({
    required this.time,
    required this.age,
    required this.story,
    required this.frame,
    required this.decoration,
    required this.stickers,
    this.selectedSticker,
    this.reactSticker,
    this.reactAge,
    this.speech,
  });

  final double time;

  /// Seconds since the decoration was recognised, or null.
  final double? age;
  final double? story;
  final Rect frame;
  final Decor? decoration;
  final List<Sticker> stickers;
  final int? selectedSticker;
  final int? reactSticker;
  final double? reactAge;
  final String? speech;

  @override
  void paint(Canvas canvas, Size size) {
    final decoration = this.decoration;
    final age = this.age;
    if (decoration != null && age != null) {
      // Twinkles scattered over the decoration.
      for (var i = 0; i < 12; i++) {
        final p = Offset(
          frame.left + _hash(i, 7) * frame.width,
          frame.top + _hash(i, 8) * frame.height,
        );
        final pulse = math.sin(time * (1.5 + _hash(i, 9) * 1.5) + i * 1.7);
        paintSparkle(
          canvas,
          p,
          7 * math.max(0, pulse),
          const Color(0xCCFFF3C4),
        );
      }
      _paintBurst(
        canvas,
        Offset(frame.center.dx, frame.top + 20),
        age / 1.1,
        11,
      );
      if (story == null) _paintLeaders(canvas, decoration, size, age);
      if (story != null) _paintStory(canvas, decoration, story!);
    }
    for (var i = 0; i < stickers.length; i++) {
      final s = stickers[i];
      canvas.drawOval(
        Rect.fromCenter(
          center: s.position + Offset(0, s.size * 0.52),
          width: s.size * 0.7,
          height: s.size * 0.14,
        ),
        Paint()..color = const Color(0x33000000),
      );
      if (i == selectedSticker) {
        canvas.drawCircle(
          s.position,
          s.size * 0.72,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xCCFFFFFF),
        );
      }
      // Every ornament moves a little, in step with its 3D model.
      final t = time + i * 0.37;
      var lift = 0.0, turn = 0.0, squeezeX = 1.0;
      switch (ornamentMotion(s.model)) {
        case OrnamentMotion.spin:
          squeezeX = math.cos(t * 2 * math.pi / 4);
          lift = s.size * 0.05 * math.sin(t * 2);
        case OrnamentMotion.hop:
          lift = s.size * 0.16 * math.sin(t * math.pi / 0.9).abs();
        case OrnamentMotion.bob:
          lift = s.size * 0.1 * math.sin(t * 2);
          turn = 0.05 * math.sin(t * 1.3);
        case OrnamentMotion.swing:
          turn = 0.16 * math.sin(t * 2 * math.pi / 1.8);
      }
      // A tapped ornament jumps and flips, then says its line.
      final reactAge = i == reactSticker ? this.reactAge : null;
      if (reactAge != null && reactAge < 0.9) {
        final f = reactAge / 0.9;
        lift += s.size * 0.6 * math.sin(math.pi * f);
        squeezeX *= math.cos(2 * math.pi * f);
      }
      if (reactAge != null && reactAge < 4.5 && speech != null) {
        _paintSpeech(canvas, s, speech!, reactAge, size);
      }
      final image = OrnamentArt.image(s.model);
      canvas.save();
      canvas.translate(s.position.dx, s.position.dy - lift);
      canvas.rotate(s.rotation + turn);
      if (image == null) {
        paintGlyph(canvas, Glyph.star, Offset.zero, s.size);
      } else {
        canvas.scale(squeezeX, 1);
        paintImage(
          canvas: canvas,
          rect: Rect.fromCenter(
            center: Offset.zero,
            width: s.size * 1.15,
            height: s.size * 1.15,
          ),
          image: image,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        );
      }
      canvas.restore();
    }
  }

  void _paintSpeech(
    Canvas canvas,
    Sticker s,
    String text,
    double age,
    Size size,
  ) {
    final opacity =
        (age / 0.2).clamp(0.0, 1.0) * ((4.5 - age) / 0.4).clamp(0.0, 1.0);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: kInk.withValues(alpha: opacity),
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 210);
    final w = painter.width + 24, h = painter.height + 16;
    final tip = s.position - Offset(0, s.size * 0.75);
    final rect = Rect.fromLTWH(tip.dx - w / 2, tip.dy - h - 10, w, h);
    final bubble = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(14)))
      ..moveTo(tip.dx - 8, rect.bottom - 1)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + 8, rect.bottom - 1)
      ..close();
    canvas.drawShadow(bubble, Colors.black, 4, false);
    canvas.drawPath(
      bubble,
      Paint()..color = Colors.white.withValues(alpha: 0.96 * opacity),
    );
    painter.paint(canvas, rect.topLeft + const Offset(12, 8));
  }

  void _paintLeaders(Canvas canvas, Decor decoration, Size size, double age) {
    final materials = decoration.materials;
    for (var i = 0; i < materials.length; i++) {
      final appear = ((age - 0.1 - i * 0.12) / 0.3).clamp(0.0, 1.0);
      if (appear <= 0) continue;
      final pin = materials[i].pin ?? defaultPin(i, materials.length);
      final anchor =
          frame.topLeft + Offset(pin.dx * frame.width, pin.dy * frame.height);
      final end = Offset.lerp(
        anchor,
        labelCentre(anchor, frame, size),
        appear,
      )!;
      canvas.drawLine(
        anchor,
        end,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2,
      );
      canvas.drawCircle(anchor, 6.5 * appear, Paint()..color = Colors.white);
      canvas.drawCircle(
        anchor,
        4 * appear,
        Paint()
          ..color = materials[i].recycled ? const Color(0xFF2FA35B) : kGold,
      );
    }
  }

  void _paintStory(Canvas canvas, Decor decoration, double u) {
    final sources = storyMaterials(decoration);
    if (sources.isEmpty) return;
    final copies = (24 ~/ sources.length).clamp(2, 6);
    final total = sources.length * copies;
    const perRow = 7;
    final target = frame.center;
    for (var k = 0; k < total; k++) {
      final glyph = glyphForMaterial(sources[k % sources.length].name);
      final row = k ~/ perRow;
      final col = k % perRow;
      final pile = Offset(
        frame.center.dx +
            (col - (perRow - 1) / 2) * 36 +
            (_hash(k, 21) - 0.5) * 14,
        frame.bottom - 14 - row * 30 + (_hash(k, 22) - 0.5) * 8,
      );
      final tilt = (_hash(k, 23) - 0.5) * 0.9;
      final drop = Curves.bounceOut.transform(
        ((u - k / total * 0.22) / 0.14).clamp(0.0, 1.0),
      );
      final fly = Curves.easeInOutCubic.transform(
        ((u - 0.48 - k / total * 0.2) / 0.2).clamp(0.0, 1.0),
      );
      if (fly >= 1) continue;
      Offset p;
      if (fly <= 0) {
        p = Offset.lerp(Offset(pile.dx, frame.top - 320), pile, drop)!;
      } else {
        final control = Offset(pile.dx + (k.isEven ? 90 : -90), frame.top - 10);
        final a = Offset.lerp(pile, control, fly)!;
        final b = Offset.lerp(control, target, fly)!;
        p = Offset.lerp(a, b, fly)!;
      }
      paintGlyph(
        canvas,
        glyph,
        p,
        38 * (1 - fly * 0.8),
        rotation: tilt + fly * 5,
      );
    }
    // The finished piece is revealed with a glow and a burst of sparkles.
    final reveal = ((u - 0.82) / 0.18).clamp(0.0, 1.0);
    if (reveal > 0) {
      canvas.drawCircle(
        target,
        frame.width * 0.55 * Curves.easeOut.transform(reveal),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * (1 - reveal)
          ..color = const Color(0xFFF8DC7A).withValues(alpha: 1 - reveal),
      );
      _paintBurst(canvas, target, reveal, 31, reach: frame.width * 0.6);
    }
  }

  @override
  bool shouldRepaint(_EffectsPainter oldDelegate) => true;
}
