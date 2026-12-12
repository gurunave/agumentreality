import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../services/making_photos.dart';
import '../theme.dart';
import '../widgets/camera_feed.dart';

/// Takes making-of photos with the app's own camera. Pops with the stored
/// file names of the photos taken.
class MakingCameraScreen extends StatefulWidget {
  const MakingCameraScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<MakingCameraScreen> createState() => _MakingCameraScreenState();
}

class _MakingCameraScreenState extends State<MakingCameraScreen> {
  final GlobalKey<CameraFeedState> _feedKey = GlobalKey();
  final List<String> _taken = [];
  bool _busy = false;

  Future<void> _shoot() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final jpeg = await _feedKey.currentState?.takePhoto();
      if (jpeg == null) return;
      HapticFeedback.mediumImpact();
      final name = await MakingPhotos.importBytes(jpeg);
      if (name != null && mounted) setState(() => _taken.add(name));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("The photo couldn't be taken.")),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_taken);
      },
      child: Scaffold(
        backgroundColor: kPineDeep,
        body: Stack(
          fit: StackFit.expand,
          children: [
            CameraFeed(
              key: _feedKey,
              embedder: widget.services.embedder,
              onEmbedding: (_) {},
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton.filledTonal(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).pop(_taken),
                        icon: const Icon(Icons.arrow_back),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _taken.isEmpty
                          ? 'Take photos of the making'
                          : '${_taken.length} taken',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        shadows: [Shadow(blurRadius: 6)],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(width: 88),
                        SizedBox(
                          width: 76,
                          height: 76,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: kCream,
                              foregroundColor: kPine,
                              shape: const CircleBorder(),
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: _busy ? null : _shoot,
                            child: const Icon(Icons.photo_camera, size: 34),
                          ),
                        ),
                        SizedBox(
                          width: 88,
                          child: _taken.isEmpty
                              ? null
                              : TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () =>
                                      Navigator.of(context).pop(_taken),
                                  child: const Text('Done'),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
