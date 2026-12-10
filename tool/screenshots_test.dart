// Renders the real app screens to PNG files with sample data, with a drawn
// scene standing in for the camera.
//
//   flutter test tool/screenshots_test.dart
//
// Images are written to build/screenshots/.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:decor_lens/app_services.dart';
import 'package:decor_lens/ar/ar_scene.dart';
import 'package:decor_lens/ar/glyphs.dart';
import 'package:decor_lens/ar/motion.dart';
import 'package:decor_lens/models/decoration.dart';
import 'package:decor_lens/screens/decorations_screen.dart';
import 'package:decor_lens/screens/detail_screen.dart';
import 'package:decor_lens/screens/edit_screen.dart';
import 'package:decor_lens/screens/pin_screen.dart';
import 'package:decor_lens/screens/scan_screen.dart';
import 'package:decor_lens/screens/teach_screen.dart';
import 'package:decor_lens/services/decoration_store.dart';
import 'package:decor_lens/services/embedder.dart';
import 'package:decor_lens/services/matcher.dart';
import 'package:decor_lens/services/reference_store.dart';
import 'package:decor_lens/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _NoEmbedder implements Embedder {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Float32List _vec(int axis) => l2Normalize(Float32List(8)..[axis] = 1);

enum _Scene { tree, snowman }

/// A drawn office corner with a decoration, standing in for the camera.
class _FakeCamera extends StatefulWidget {
  const _FakeCamera({required this.scene, this.embedding, this.onEmbedding});

  final _Scene scene;
  final Float32List? embedding;
  final ValueChanged<Float32List>? onEmbedding;

  @override
  State<_FakeCamera> createState() => _FakeCameraState();
}

class _FakeCameraState extends State<_FakeCamera> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (var i = 0; i < 3; i++) {
        widget.onEmbedding?.call(widget.embedding ?? _vec(7));
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _ScenePainter(widget.scene), size: Size.infinite);
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene);

  final _Scene scene;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final floorY = h * 0.66;
    // Wall, window and floor.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFD9D4CA),
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.62, h * 0.08, w * 0.5, h * 0.3),
      Paint()..color = const Color(0xFFBFD6E4),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, floorY, w, h - floorY),
      Paint()..color = const Color(0xFF8E8778),
    );
    // A desk partition on the left.
    canvas.drawRect(
      Rect.fromLTWH(-w * 0.1, h * 0.42, w * 0.32, floorY - h * 0.42 + 30),
      Paint()..color = const Color(0xFF6F7F8C),
    );
    final cx = w * 0.5;
    if (scene == _Scene.tree) {
      // A tree built from rows of green bottles, with paper stars.
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, floorY - 10), width: 34, height: 60),
        Paint()..color = const Color(0xFF7A5230),
      );
      const rows = 7;
      for (var r = 0; r < rows; r++) {
        final y = h * 0.24 + r * (floorY - h * 0.28) / rows;
        final count = r + 1;
        for (var i = 0; i < count; i++) {
          final x = cx + (i - (count - 1) / 2) * 30;
          final shade = Color.lerp(
            const Color(0xFF2F8F4E),
            const Color(0xFF1E6B3A),
            (i + r) % 3 / 2,
          )!;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, y + 16), width: 24, height: 36),
              const Radius.circular(8),
            ),
            Paint()..color = shade,
          );
          canvas.drawRect(
            Rect.fromCenter(center: Offset(x, y - 6), width: 9, height: 10),
            Paint()..color = const Color(0xFFE9E3D2),
          );
        }
      }
      final star = Paint()..color = const Color(0xFFE2B93B);
      canvas.drawCircle(Offset(cx, h * 0.215), 15, star);
      for (final o in const [
        Offset(-48, 0.42),
        Offset(40, 0.36),
        Offset(-12, 0.5),
        Offset(70, 0.55),
      ]) {
        canvas.drawCircle(
          Offset(cx + o.dx, h * o.dy),
          7,
          Paint()..color = const Color(0xFFC73A2E),
        );
      }
    } else {
      // A snowman from stacked paper cups with a scarf.
      final white = Paint()..color = const Color(0xFFF6F4EE);
      final rim = Paint()
        ..color = const Color(0xFFCFCBC0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      void ball(Offset c, double r) {
        canvas.drawCircle(c, r, white);
        for (var a = 0; a < 10; a++) {
          final p = c + Offset.fromDirection(a * 0.628, r * 0.62);
          canvas.drawCircle(p, r * 0.2, rim);
        }
        canvas.drawCircle(c, r * 0.2, rim);
      }

      ball(Offset(cx, floorY - 80), 88);
      ball(Offset(cx, floorY - 215), 62);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, floorY - 160),
            width: 120,
            height: 20,
          ),
          const Radius.circular(10),
        ),
        Paint()..color = const Color(0xFFC73A2E),
      );
      canvas.drawRect(
        Rect.fromLTWH(cx + 26, floorY - 160, 20, 62),
        Paint()..color = const Color(0xFFC73A2E),
      );
      final dark = Paint()..color = const Color(0xFF2A2A2A);
      canvas.drawCircle(Offset(cx - 20, floorY - 230), 6, dark);
      canvas.drawCircle(Offset(cx + 20, floorY - 230), 6, dark);
      canvas.drawPath(
        Path()
          ..moveTo(cx, floorY - 215)
          ..lineTo(cx + 36, floorY - 207)
          ..lineTo(cx, floorY - 200)
          ..close(),
        Paint()..color = const Color(0xFFE8892B),
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(cx, floorY - 300),
          width: 70,
          height: 50,
        ),
        dark,
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(cx, floorY - 276),
          width: 110,
          height: 10,
        ),
        dark,
      );
    }
    // Slight vignette so it reads as a camera view.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          size.center(Offset.zero),
          h * 0.75,
          [const Color(0x00000000), const Color(0x66000000)],
          [0.55, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) => oldDelegate.scene != scene;
}

Future<void> _loadFonts() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.view(File('$dir/$name').readAsBytesSync().buffer);
  final roboto = FontLoader('Roboto');
  for (final f in ['Regular', 'Medium', 'Bold', 'Light']) {
    roboto.addFont(read('Roboto-$f.ttf'));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<AppServices> _sampleServices() async {
  final decorations = DecorationStore()
    ..categories = const [
      'Bay Decoration',
      'Handmade Christmas Craft',
      'Snowman',
      'Eco-Friendly Christmas Tree',
    ];
  const team = 'R&D Software Development';
  const where = 'Hadash 2nd Floor';
  for (final d in const [
    Decor(
      id: 'bay',
      name: 'Winter code village',
      category: 'Bay Decoration',
      team: team,
      location: where,
      description:
          'Our bay as a snowy village, with paper houses along the partitions.',
      materials: [
        MaterialItem(name: 'Newspaper streamers', recycled: true),
        MaterialItem(name: 'Delivery box cardboard', recycled: true),
        MaterialItem(name: 'Reusable ribbon'),
      ],
    ),
    Decor(
      id: 'craft',
      name: 'Keyboard-key wreath',
      category: 'Handmade Christmas Craft',
      team: team,
      location: where,
      description: 'A wreath made from the keys of retired keyboards.',
      materials: [
        MaterialItem(name: 'Old keyboard keys', recycled: true),
        MaterialItem(name: 'Jute twine'),
      ],
    ),
    Decor(
      id: 'snowman',
      name: 'Cuppy the snowman',
      category: 'Snowman',
      team: team,
      location: where,
      description: 'Built from the paper cups our floor used in one week, stapled into two spheres.',
      materials: [
        MaterialItem(
          name: 'Used paper cups',
          recycled: true,
          note: 'Collected from the pantry over a week',
        ),
        MaterialItem(
          name: 'Old scarf',
          recycled: true,
          note: 'Donated by a teammate',
        ),
        MaterialItem(name: 'Cardboard hat', recycled: true),
        MaterialItem(name: 'Staples'),
      ],
    ),
    Decor(
      id: 'tree',
      name: 'The bottle tree',
      impactValue: 28,
      impactLabel: 'bottles saved from landfill',
      category: 'Eco-Friendly Christmas Tree',
      team: team,
      location: where,
      description:
          'A tree of 28 green bottles collected from the cafeteria, topped with a star '
          'cut from a shipping box. Nothing was bought new except the glue.',
      materials: [
        MaterialItem(
          name: 'Plastic bottles',
          recycled: true,
          note: 'Collected from the cafeteria',
        ),
        MaterialItem(
          name: 'Scrap PCB ornaments',
          recycled: true,
          note: 'Rejected boards from the lab',
        ),
        MaterialItem(
          name: 'Paper stars',
          recycled: true,
          note: 'Cut from old printouts',
        ),
        MaterialItem(name: 'Cardboard trunk', recycled: true),
        MaterialItem(name: 'Glue'),
      ],
    ),
  ]) {
    await decorations.save(d);
  }
  final references = ReferenceStore();
  for (var i = 0; i < 6; i++) {
    await references.addTaught('tree', _vec(0));
  }
  for (var i = 0; i < 3; i++) {
    await references.addTaught('snowman', _vec(1));
  }
  return AppServices(
    decorations: decorations,
    references: references,
    embedder: _NoEmbedder(),
  );
}

void main() {
  final boundaryKey = GlobalKey();

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget screen, {
    Duration wait = const Duration(seconds: 3),
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: screen,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(wait);
    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('build/screenshots/$name.png')
        ..createSync(recursive: true);
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox.shrink());
  }

  setUpAll(_loadFonts);

  testWidgets('render screenshots', (tester) async {
    debugDisableShadows = false;
    final services = await _sampleServices();
    final tree = services.decorations.byId('tree')!;

    final tracker = MotionTracker(useSensor: false);
    Widget scan(
      _Scene scene,
      int? axis, {
      bool story = false,
      bool decorating = false,
      List<Sticker> stickers = const [],
    }) => ScanScreen(
      services: services,
      tracker: tracker,
      startStory: story,
      startDecorating: decorating,
      initialStickers: stickers,
      feedBuilder: (cb) => _FakeCamera(
        scene: scene,
        embedding: axis == null ? null : _vec(axis),
        onEmbedding: axis == null ? null : cb,
      ),
    );

    await shoot(tester, '1-scan-looking', scan(_Scene.tree, null));
    await shoot(tester, '2-tree-labels-snow-bubble', scan(_Scene.tree, 0));
    await shoot(tester, '3-snowman-recognised', scan(_Scene.snowman, 1));
    await shoot(
      tester,
      '4-story-a-waste-pile',
      scan(_Scene.tree, 0, story: true),
      wait: const Duration(milliseconds: 2300),
    );
    await shoot(
      tester,
      '5-story-b-coming-together',
      scan(_Scene.tree, 0, story: true),
      wait: const Duration(milliseconds: 3900),
    );
    await shoot(
      tester,
      '6-story-c-reveal',
      scan(_Scene.tree, 0, story: true),
      wait: const Duration(milliseconds: 5650),
    );
    await shoot(
      tester,
      '7-decorate-mode',
      scan(
        _Scene.tree,
        0,
        decorating: true,
        stickers: const [
          Sticker(glyph: Glyph.star, position: Offset(180, 150), size: 70),
          Sticker(
            glyph: Glyph.bauble,
            position: Offset(112, 372),
            size: 56,
            rotation: 0.2,
          ),
          Sticker(
            glyph: Glyph.bell,
            position: Offset(250, 318),
            size: 54,
            rotation: -0.2,
          ),
          Sticker(glyph: Glyph.gift, position: Offset(76, 520), size: 72),
          Sticker(glyph: Glyph.snowman, position: Offset(292, 500), size: 96),
          Sticker(
            glyph: Glyph.candy,
            position: Offset(220, 420),
            size: 50,
            rotation: 0.3,
          ),
        ],
      ),
    );
    await shoot(
      tester,
      '8-place-labels',
      PinScreen(
        services: services,
        decorationId: 'tree',
        feedBuilder: (cb) => const _FakeCamera(scene: _Scene.tree),
      ),
    );
    services.settings.arEffects = false;
    await shoot(tester, '9-effects-off-card', scan(_Scene.tree, 0));
    services.settings.arEffects = true;
    await shoot(
      tester,
      '10-full-story',
      DetailScreen(services: services, decorationId: 'tree'),
    );
    await shoot(
      tester,
      '11-decorations-list',
      DecorationsScreen(services: services),
    );
    await shoot(
      tester,
      '12-edit-decoration',
      EditScreen(services: services, existing: tree),
    );
    await shoot(
      tester,
      '13-teach-the-camera',
      TeachScreen(
        services: services,
        decorationId: 'snowman',
        feedBuilder: (cb) =>
            _FakeCamera(scene: _Scene.snowman, onEmbedding: cb),
      ),
    );
    debugDisableShadows = true;
  });
}
