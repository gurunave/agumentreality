import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/decoration.dart';
import '../theme.dart';

/// Pictures of labels, drawn by Flutter and handed to the 3D AR view, which
/// shows them as boards standing in the room. They are fully opaque on
/// purpose: the 3D view is not guaranteed to blend see-through pixels.

Future<Uint8List> _toPng(ui.Picture picture, int width, int height) async {
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

TextPainter _text(
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
  int? maxLines,
}) {
  return TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    maxLines: maxLines,
    ellipsis: maxLines == null ? null : '…',
  )..layout(maxWidth: maxWidth);
}

/// A material's name on a coloured board (green when recycled).
Future<Uint8List> renderMaterialBoard(MaterialItem material) async {
  const height = 128.0;
  const padding = 34.0;
  final foreground = material.recycled ? Colors.white : kInk;
  final name = _text(
    material.name,
    TextStyle(color: foreground, fontSize: 52, fontWeight: FontWeight.w700),
    maxWidth: 640,
    maxLines: 1,
  );
  final icon = material.recycled
      ? _text(
          String.fromCharCode(Icons.recycling.codePoint),
          TextStyle(
            color: foreground,
            fontSize: 60,
            fontFamily: Icons.recycling.fontFamily,
            package: Icons.recycling.fontPackage,
          ),
        )
      : null;
  final iconWidth = icon == null ? 0.0 : icon.width + 16;
  final width = (padding * 2 + iconWidth + name.width).ceilToDouble();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final rect = Rect.fromLTWH(0, 0, width, height);
  canvas.drawRect(rect, Paint()..color = Colors.white);
  canvas.drawRect(
    rect.deflate(7),
    Paint()..color = material.recycled ? kPine : kCream,
  );
  icon?.paint(canvas, Offset(padding, (height - icon.height) / 2));
  name.paint(canvas, Offset(padding + iconWidth, (height - name.height) / 2));
  return _toPng(recorder.endRecording(), width.toInt(), height.toInt());
}

/// The headline eco number on a square board.
Future<Uint8List> renderEcoBoard(Decor decoration) async {
  const side = 384.0;
  final total = decoration.materials.length;
  final custom = decoration.impactValue;
  final value = custom != null
      ? '$custom'
      : total == 0
      ? ''
      : '${(decoration.recycledCount * 100 / total).round()}%';
  final label = custom != null ? decoration.impactLabel : 'recycled or reused';

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const rect = Rect.fromLTWH(0, 0, side, side);
  canvas.drawRect(rect, Paint()..color = kGold);
  canvas.drawRect(rect.deflate(14), Paint()..color = kCream);
  final number = _text(
    value,
    const TextStyle(color: kPine, fontSize: 150, fontWeight: FontWeight.w700),
    maxWidth: side - 40,
    maxLines: 1,
  );
  final caption = _text(
    label,
    const TextStyle(
      color: kInk,
      fontSize: 40,
      fontWeight: FontWeight.w500,
      height: 1.1,
    ),
    maxWidth: side - 60,
    maxLines: 2,
  );
  final block = number.height + caption.height;
  number.paint(
    canvas,
    Offset((side - number.width) / 2, (side - block) / 2 - 6),
  );
  caption.paint(
    canvas,
    Offset((side - caption.width) / 2, (side - block) / 2 + number.height),
  );
  return _toPng(recorder.endRecording(), side.toInt(), side.toInt());
}
