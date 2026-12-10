import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/camera_feed.dart';
import '../widgets/reticle.dart';

/// Save shots of a decoration so the camera can recognise it later.
class TeachScreen extends StatefulWidget {
  const TeachScreen({
    super.key,
    required this.services,
    required this.decorationId,
    this.feedBuilder,
  });

  final AppServices services;
  final FeedBuilder? feedBuilder;
  final String decorationId;

  @override
  State<TeachScreen> createState() => _TeachScreenState();
}

class _TeachScreenState extends State<TeachScreen> {
  Float32List? _latest;
  bool _flash = false;

  void _onShot(Float32List embedding) {
    final first = _latest == null;
    _latest = embedding;
    if (first && mounted) setState(() {});
  }

  Future<void> _capture() async {
    final latest = _latest;
    if (latest == null) return;
    HapticFeedback.mediumImpact();
    setState(() => _flash = true);
    await widget.services.references.addTaught(widget.decorationId, latest);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (mounted) setState(() => _flash = false);
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    final name =
        services.decorations.byId(widget.decorationId)?.name ?? 'decoration';
    return Scaffold(
      backgroundColor: kPineDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.feedBuilder?.call(_onShot) ??
              CameraFeed(embedder: services.embedder, onEmbedding: _onShot),
          const Reticle(color: kGold),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flash ? 0.6 : 0,
              duration: const Duration(milliseconds: 100),
              child: const ColoredBox(color: Colors.white),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: services.references,
                builder: (context, _) {
                  final taught = services.references.taughtCount(
                    widget.decorationId,
                  );
                  return Column(
                    children: [
                      Row(
                        children: [
                          IconButton.filledTonal(
                            tooltip: 'Back',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Teaching: $name',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                shadows: [Shadow(blurRadius: 6)],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: kCream,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          children: [
                            Text(
                              taught == 0
                                  ? 'Fill the frame with the decoration and save a shot.'
                                  : '$taught of about $kSuggestedShots shots saved. Move to a '
                                        'different angle or distance for the next one.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (taught > 0) ...[
                                  OutlinedButton(
                                    onPressed: () => services.references
                                        .removeLastTaught(widget.decorationId),
                                    child: const Text('Undo last'),
                                  ),
                                ],
                                FilledButton.icon(
                                  onPressed: _latest == null ? null : _capture,
                                  icon: const Icon(Icons.add_a_photo_outlined),
                                  label: const Text('Save shot'),
                                ),
                                if (taught > 0) ...[
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    child: const Text('Done'),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
