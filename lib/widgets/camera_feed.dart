import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../services/embedder.dart';
import '../services/frame_converter.dart';
import '../theme.dart';

/// Builds a stand-in for the camera, used to render preview screenshots.
typedef FeedBuilder = Widget Function(ValueChanged<Float32List> onEmbedding);

/// Full-screen live camera view that reports a fingerprint of what the
/// camera sees a few times a second.
class CameraFeed extends StatefulWidget {
  const CameraFeed({
    super.key,
    required this.embedder,
    required this.onEmbedding,
  });

  final Embedder embedder;
  final ValueChanged<Float32List> onEmbedding;

  @override
  State<CameraFeed> createState() => CameraFeedState();
}

class CameraFeedState extends State<CameraFeed> with WidgetsBindingObserver {
  CameraController? _controller;
  CameraDescription? _camera;
  String? _error;
  bool _busy = false;
  bool _starting = false;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _stop();
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      _start();
    }
  }

  Future<void> _stop() async {
    final controller = _controller;
    _controller = null;
    if (mounted) setState(() {});
    await controller?.dispose();
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('noCamera', 'This device has no camera.');
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _camera = camera;
      await controller.startImageStream((image) => _onFrame(image, camera));
      setState(() {
        _controller = controller;
        _error = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code.toLowerCase().contains('denied')
            ? 'Camera access is off. Allow the camera for Decor Lens in your phone settings, then try again.'
            : "The camera couldn't start. ${e.description ?? e.code}";
      });
    } finally {
      _starting = false;
    }
  }

  /// Takes a full-resolution photo (JPEG bytes), or null if it failed.
  /// Recognition pauses for a moment while the photo is taken.
  Future<Uint8List?> takePhoto() async {
    final controller = _controller;
    final camera = _camera;
    if (controller == null || camera == null) return null;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      final file = await controller.takePicture();
      return await file.readAsBytes();
    } catch (e) {
      debugPrint('Photo failed: $e');
      return null;
    } finally {
      try {
        if (identical(controller, _controller) &&
            !controller.value.isStreamingImages) {
          await controller.startImageStream((image) => _onFrame(image, camera));
        }
      } catch (e) {
        debugPrint('Could not resume the camera stream: $e');
      }
    }
  }

  void _onFrame(CameraImage image, CameraDescription camera) {
    final now = DateTime.now();
    if (_busy || !mounted || now.difference(_lastFrame) < kFrameInterval) {
      return;
    }
    _busy = true;
    _lastFrame = now;
    try {
      final isYuv = image.format.group == ImageFormatGroup.yuv420;
      if (isYuv && image.planes.length < 3) return;
      final input = frameToModelInput(
        width: image.width,
        height: image.height,
        planes: [
          for (final p in image.planes)
            FramePlane(
              bytes: p.bytes,
              bytesPerRow: p.bytesPerRow,
              bytesPerPixel: p.bytesPerPixel,
            ),
        ],
        format: isYuv ? FrameFormat.yuv420 : FrameFormat.bgra8888,
        // Android hands over frames in sensor orientation; iOS frames are
        // already upright in portrait.
        rotation: Platform.isAndroid
            ? frameRotation(
                camera.sensorOrientation,
                _controller?.value.deviceOrientation,
              )
            : 0,
      );
      widget.onEmbedding(widget.embedder.embed(input));
    } catch (e) {
      debugPrint('Frame skipped: $e');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_error != null) {
      return ColoredBox(
        color: kPineDeep,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kCream, fontSize: 16),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    setState(() => _error = null);
                    _start();
                  },
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(
        color: kPineDeep,
        child: Center(child: CircularProgressIndicator(color: kCream)),
      );
    }
    final size = controller.value.previewSize!;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          // previewSize is reported in landscape; the app is portrait only.
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }
}

/// How far a camera frame must be turned to appear upright, given how the
/// sensor is mounted and how the device is being held (back camera).
int frameRotation(int sensorOrientation, DeviceOrientation? device) {
  final held = switch (device) {
    DeviceOrientation.landscapeLeft => 90,
    DeviceOrientation.portraitDown => 180,
    DeviceOrientation.landscapeRight => 270,
    _ => 0,
  };
  return (sensorOrientation - held + 360) % 360;
}
