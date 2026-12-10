import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../ar/ar_scene.dart';
import '../theme.dart';
import '../widgets/camera_feed.dart';
import '../widgets/reticle.dart';

/// Drag each material's label onto the part of the decoration it describes.
class PinScreen extends StatefulWidget {
  const PinScreen({
    super.key,
    required this.services,
    required this.decorationId,
    this.feedBuilder,
  });

  final AppServices services;
  final String decorationId;
  final FeedBuilder? feedBuilder;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  late final List<Offset> _pins;

  @override
  void initState() {
    super.initState();
    final materials =
        widget.services.decorations.byId(widget.decorationId)?.materials ??
        const [];
    _pins = [
      for (var i = 0; i < materials.length; i++)
        materials[i].pin ?? defaultPin(i, materials.length),
    ];
  }

  Future<void> _save() async {
    final store = widget.services.decorations;
    final decoration = store.byId(widget.decorationId);
    if (decoration != null) {
      await store.save(
        decoration.withMaterials([
          for (var i = 0; i < decoration.materials.length; i++)
            decoration.materials[i].withPin(i < _pins.length ? _pins[i] : null),
        ]),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    final decoration = services.decorations.byId(widget.decorationId);
    final materials = decoration?.materials ?? const [];
    return Scaffold(
      backgroundColor: kPineDeep,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final frame = reticleRect(size);
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.feedBuilder?.call((_) {}) ??
                  CameraFeed(embedder: services.embedder, onEmbedding: (_) {}),
              const Reticle(color: kGold),
              CustomPaint(
                painter: _PinLines(frame: frame, pins: _pins, size: size),
              ),
              for (var i = 0; i < materials.length; i++)
                () {
                  final anchor =
                      frame.topLeft +
                      Offset(
                        _pins[i].dx * frame.width,
                        _pins[i].dy * frame.height,
                      );
                  final centre = labelCentre(anchor, frame, size);
                  return Positioned(
                    left: centre.dx,
                    top: centre.dy,
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, -0.5),
                      child: GestureDetector(
                        onPanUpdate: (details) => setState(() {
                          final moved =
                              _pins[i] +
                              Offset(
                                details.delta.dx / frame.width,
                                details.delta.dy / frame.height,
                              );
                          _pins[i] = Offset(
                            moved.dx.clamp(-0.1, 1.1),
                            moved.dy.clamp(-0.3, 1.3),
                          );
                        }),
                        child: Padding(
                          // A bigger area to grab.
                          padding: const EdgeInsets.all(10),
                          child: MaterialLabel(material: materials[i]),
                        ),
                      ),
                    ),
                  );
                }(),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton.filledTonal(
                            tooltip: 'Back',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: _save,
                            child: const Text('Save labels'),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: kCream,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          materials.isEmpty
                              ? 'Add materials to this decoration first.'
                              : 'Frame the decoration inside the corners, then drag each label '
                                    'so its dot sits on that material.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PinLines extends CustomPainter {
  _PinLines({required this.frame, required this.pins, required this.size});

  final Rect frame;
  final List<Offset> pins;
  final Size size;

  @override
  void paint(Canvas canvas, Size _) {
    for (final pin in pins) {
      final anchor =
          frame.topLeft + Offset(pin.dx * frame.width, pin.dy * frame.height);
      canvas.drawLine(
        anchor,
        labelCentre(anchor, frame, size),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2,
      );
      canvas.drawCircle(anchor, 7, Paint()..color = Colors.white);
      canvas.drawCircle(anchor, 4.5, Paint()..color = kGold);
    }
  }

  @override
  bool shouldRepaint(_PinLines oldDelegate) => true;
}
