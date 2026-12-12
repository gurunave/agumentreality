import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../ar/glyphs.dart';
import '../theme.dart';

/// Shows a photo taken in the app inside a "Christmas 2026" frame and lets
/// the visitor save or share it.
class PhotoScreen extends StatefulWidget {
  const PhotoScreen({super.key, required this.png, this.title, this.team});

  final Uint8List png;

  /// The decoration in the photo, if one was recognised.
  final String? title;
  final String? team;

  @override
  State<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends State<PhotoScreen> {
  final GlobalKey _frameKey = GlobalKey();
  bool _framed = true;
  bool _busy = false;

  /// The picture as shown: with the frame if it is switched on.
  Future<Uint8List> _render() async {
    final boundary = _frameKey.currentContext?.findRenderObject();
    if (_framed && boundary is RenderRepaintBoundary) {
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data != null) return data.buffer.asUint8List();
    }
    return widget.png;
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/christmas-2026-${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(await _render());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: 'Christmas 2026',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text("The photo couldn't be shared. $e")),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// One tap: straight into the gallery. Falls back to the share sheet
  /// where that isn't possible.
  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    var saved = false;
    try {
      saved =
          await const MethodChannel('decor_lens/gallery')
              .invokeMethod<bool>('savePng', {'bytes': await _render()}) ??
          false;
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved to the gallery, in "Decor Lens".')),
      );
    } else {
      await _share();
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = Image.memory(widget.png, fit: BoxFit.contain);
    return Scaffold(
      backgroundColor: kPineDeep,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: _framed
                      ? FittedBox(
                          child: RepaintBoundary(
                            key: _frameKey,
                            child: PhotoFrame(
                              title: widget.title,
                              team: widget.team,
                              child: photo,
                            ),
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: photo,
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Back to camera',
                    color: kCream,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                  FilterChip(
                    label: const Text('Frame'),
                    selected: _framed,
                    onSelected: (on) => setState(() => _framed = on),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: kCream,
                      foregroundColor: kPine,
                    ),
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.download),
                    label: const Text('Save'),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Share',
                    color: kCream,
                    onPressed: _busy ? null : _share,
                    icon: const Icon(Icons.ios_share),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A festive border with "Christmas 2026" on top and the decoration and team
/// underneath.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({super.key, required this.child, this.title, this.team});

  final Widget child;
  final String? title;
  final String? team;

  @override
  Widget build(BuildContext context) {
    final title = this.title, team = this.team;
    return Container(
      width: 360,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: kCream,
        border: Border.all(color: kBerry, width: 5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const GlyphIcon(Glyph.star, size: 22),
              const SizedBox(width: 8),
              Text(
                'CHRISTMAS 2026',
                style: TextStyle(
                  color: kBerry,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.5,
                ),
              ),
              const SizedBox(width: 8),
              const GlyphIcon(Glyph.star, size: 22),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: kGold, width: 3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: child,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const GlyphIcon(Glyph.bell, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title == null || title.isEmpty
                          ? 'Merry Christmas!'
                          : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kPineDeep,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (team != null && team.isNotEmpty)
                      Text(
                        'Team $team',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kInk, fontSize: 13),
                      ),
                  ],
                ),
              ),
              const GlyphIcon(Glyph.candy, size: 26),
            ],
          ),
        ],
      ),
    );
  }
}
