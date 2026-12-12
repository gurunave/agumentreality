import 'dart:math' as math;
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../ar/ar_scene.dart';
import '../ar/boards.dart';
import '../ar/glyphs.dart';
import '../ar/models3d.dart';
import '../ar/reactions.dart';
import '../widgets/ornament_picker.dart';
import '../models/decoration.dart';
import '../services/making_photos.dart';
import '../theme.dart';
import 'photo_screen.dart';

const String _viewType = 'decor_lens/ar_view';
const MethodChannel _arcore = MethodChannel('decor_lens/arcore');

/// How tall the real decoration is, which sets how far apart the 3D labels
/// and effects are spread.
enum _SceneSize {
  auto('Auto', 1.0),
  small('Table-top', 0.45),
  medium('Waist-high', 1.0),
  large('Person-high', 1.7);

  const _SceneSize(this.label, this.metres);

  final String label;
  final double metres;
}

/// True 3D AR: ARCore tracks the room, and labels, snow, the build story and
/// ornaments are anchored to real positions you can walk around.
///
/// The camera cannot recognise decorations in this mode, so the decoration
/// is chosen before opening it and the user taps where it stands.
class Ar3dScreen extends StatefulWidget {
  const Ar3dScreen({super.key, required this.services, this.decorationId});

  final AppServices services;
  final String? decorationId;

  @override
  State<Ar3dScreen> createState() => _Ar3dScreenState();
}

class _Ar3dScreenState extends State<Ar3dScreen> {
  /// null while checking; otherwise ARCore's availability name.
  String? _availability;
  bool _viewReady = false;
  MethodChannel? _view;
  bool _planeFound = false;
  String? _error;

  _SceneSize _size = _SceneSize.auto;
  bool _photosShown = false;

  /// Whether the ring in the middle of the view is on a surface.
  bool _aimOk = false;
  int? _sceneId;
  bool _storyPlaying = false;
  Timer? _storyTimer;
  bool _decorating = false;
  Ornament3d _ornament = kOrnaments3d.first;
  final List<int> _ornamentIds = [];
  bool _busy = false;

  /// The placed thing that drags, pinches and the buttons act on.
  int? _selectedId;
  final Map<int, double> _scales = {};
  final Map<int, double> _yaws = {};
  double _gestureScale = 1;
  double _gestureYaw = 0;
  DateTime _lastMove = DateTime(0);

  /// Which model each placed ornament is, and what one last said.
  final Map<int, String> _ornamentModels = {};
  String? _speech;
  Timer? _speechTimer;

  /// A tapped ornament jumps, makes a sound and says something.
  void _react(int id) {
    final decoration = _decoration;
    final Reaction reaction;
    if (id == _sceneId && decoration != null) {
      final fact = ecoFact(decoration, math.Random());
      reaction = Reaction('sparkle', fact ?? decoration.name);
    } else {
      reaction = reactionFor(_ornamentModels[id] ?? 'star', decoration);
    }
    _view?.invokeMethod('react', {'id': id});
    Sfx.react(reaction);
    _speechTimer?.cancel();
    setState(() => _speech = reaction.line);
    _speechTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _speech = null);
    });
  }

  Decor? get _decoration => widget.decorationId == null
      ? null
      : widget.services.decorations.byId(widget.decorationId!);

  @override
  void initState() {
    super.initState();
    _checkAvailability();
  }

  @override
  void dispose() {
    _storyTimer?.cancel();
    _view?.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _checkAvailability() async {
    if (!Platform.isAndroid) {
      setState(() => _availability = 'NOT_ANDROID');
      return;
    }
    String state;
    try {
      state =
          await _arcore.invokeMethod<String>('availability') ?? 'UNKNOWN_ERROR';
      // ARCore answers "checking" first on some phones; ask again shortly.
      for (var i = 0; i < 6 && state == 'UNKNOWN_CHECKING'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        state =
            await _arcore.invokeMethod<String>('availability') ??
            'UNKNOWN_ERROR';
      }
    } catch (e) {
      state = 'UNKNOWN_ERROR';
    }
    // Give the normal camera a moment to let go before ARCore takes it.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      _availability = state;
      _viewReady = state == 'SUPPORTED_INSTALLED';
    });
  }

  Future<void> _installArCore() async {
    try {
      await _arcore.invokeMethod<bool>('requestInstall');
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = 'Google Play Services for AR could not be installed.',
        );
      }
    }
  }

  void _onViewCreated(int id) {
    final view = MethodChannel('decor_lens/ar_view_$id');
    view.setMethodCallHandler(_onNativeCall);
    _view = view;
    if (_decoration != null) {
      _armScene();
    } else {
      setState(() => _decorating = true);
      _armOrnament();
    }
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    if (!mounted) return;
    switch (call.method) {
      case 'onPlane':
        setState(() => _planeFound = true);
      case 'onError':
        setState(() => _error = '${call.arguments}');
      case 'onAim':
        setState(() => _aimOk = call.arguments == true);
      case 'onSelected':
        HapticFeedback.selectionClick();
        final id = (call.arguments as Map)['id'] as int;
        setState(() => _selectedId = id);
        _react(id);
      case 'onPlaced':
        final args = (call.arguments as Map).cast<String, dynamic>();
        if (args['ok'] != true) {
          setState(
            () =>
                _error = 'Hold the phone steady for a moment, then tap again.',
          );
          return;
        }
        HapticFeedback.mediumImpact();
        Sfx.play(args['kind'] == 'scene' ? 'sparkle' : 'pop');
        setState(() {
          _error = null;
          if (args['kind'] == 'scene') {
            _sceneId = args['id'] as int;
          } else {
            _ornamentIds.add(args['id'] as int);
            _ornamentModels[args['id'] as int] = _ornament.id;
          }
          _selectedId = args['id'] as int;
          _scales[args['id'] as int] = (args['scale'] as num?)?.toDouble() ?? 1;
        });
        if (args['kind'] == 'scene') {
          // Surfaces no longer need to be shown once the scene is down.
          _view?.invokeMethod('showPlanes', false);
        }
    }
  }

  /// Arms the next tap to put the decoration's labels and effects down.
  Future<void> _armScene() async {
    final decoration = _decoration;
    final view = _view;
    if (decoration == null || view == null) return;
    final s = _size.metres;
    final items = <Map<String, dynamic>>[
      // Snow falling around the decoration.
      {
        'kind': 'model',
        'asset': 'assets/models3d/snow.glb',
        'size': s * 1.2,
        'x': 0.0,
        'y': 0.0,
        'z': 0.0,
      },
    ];
    final materials = decoration.materials;
    for (var i = 0; i < materials.length; i++) {
      // The label's place inside the aiming frame becomes a place on an
      // upright square, as tall as the decoration, standing on the anchor.
      final pin = materials[i].pin ?? defaultPin(i, materials.length);
      var out = pin - const Offset(0.5, 0.5);
      out = out.distance < 0.01 ? const Offset(0, -1) : out / out.distance;
      final at = pin + out * 0.2;
      final png = await renderMaterialBoard(materials[i]);
      items.add({
        'kind': 'image',
        'png': png,
        'width': s * 0.1 * _aspect(png),
        'x': (at.dx - 0.5) * s,
        'y': ((1 - at.dy) * s).clamp(s * 0.08, s * 1.5),
        'z': s * 0.18,
      });
    }
    if (materials.isNotEmpty || decoration.impactValue != null) {
      items.add({
        'kind': 'image',
        'png': await renderEcoBoard(decoration),
        'width': s * 0.3,
        'x': 0.0,
        'y': s * 1.3,
        'z': 0.0,
      });
    }
    if (!mounted) return;
    await view.invokeMethod('setTapAction', {
      'kind': 'scene',
      'once': true,
      'height': s,
      // Auto: sized from how far away the tapped spot is.
      'auto': _size == _SceneSize.auto,
      'items': items,
    });
  }

  /// Width divided by height of a PNG, read from its header.
  double _aspect(Uint8List png) {
    final header = ByteData.sublistView(png, 16, 24);
    return header.getUint32(0) / header.getUint32(4);
  }

  Future<void> _armOrnament() async {
    await _view?.invokeMethod('setTapAction', {
      'kind': 'ornament',
      'once': false,
      'height': _ornament.size,
      'items': [
        {
          'kind': 'model',
          'asset': _ornament.model,
          'size': _ornament.size,
          'x': 0.0,
          'y': 0.0,
          'z': 0.0,
        },
      ],
    });
  }

  Future<void> _setDecorating(bool on) async {
    setState(() => _decorating = on);
    if (on) {
      await _armOrnament();
    } else {
      await _view?.invokeMethod('setTapAction', null);
    }
  }

  Future<void> _playStory() async {
    final decoration = _decoration;
    final sceneId = _sceneId;
    final view = _view;
    if (decoration == null ||
        sceneId == null ||
        view == null ||
        _storyPlaying) {
      return;
    }
    final glyphs = <String>{
      for (final m in storyMaterials(decoration)) rawModelFor(m.name),
    }.take(4).toList();
    if (glyphs.isEmpty) return;
    final s = _size.metres;
    await view.invokeMethod('addItems', {
      'id': sceneId,
      'tag': 'story',
      'items': [
        for (var i = 0; i < glyphs.length; i++)
          {
            'kind': 'model',
            'asset': 'assets/models3d/story_${glyphs[i]}.glb',
            'size': s,
            // Piles sit side by side in front of the decoration.
            'x': (i - (glyphs.length - 1) / 2) * s * 0.45,
            'y': 0.0,
            'z': s * 0.6,
          },
      ],
    });
    setState(() => _storyPlaying = true);
    // The animation is 9 seconds long; take it away before it loops.
    _storyTimer = Timer(const Duration(milliseconds: 8800), () {
      _view?.invokeMethod('removeTag', {'tag': 'story'});
      if (mounted) setState(() => _storyPlaying = false);
    });
  }

  /// Shows or hides the making-of photos as boards beside the decoration.
  Future<void> _togglePhotos() async {
    final decoration = _decoration;
    final sceneId = _sceneId;
    final view = _view;
    if (decoration == null || sceneId == null || view == null) return;
    if (_photosShown) {
      await view.invokeMethod('removeTag', {'tag': 'photos'});
      setState(() => _photosShown = false);
      return;
    }
    final s = _size.metres;
    final items = <Map<String, dynamic>>[];
    final photos = decoration.making.take(6).toList();
    for (var i = 0; i < photos.length; i++) {
      final file = MakingPhotos.file(photos[i]);
      if (!await file.exists()) continue;
      // Alternate right and left of the decoration, in two rows.
      final side = i.isEven ? 1 : -1;
      final column = i ~/ 2;
      items.add({
        'kind': 'image',
        'png': await file.readAsBytes(),
        'width': s * 0.42,
        'x': side * s * (0.85 + 0.1 * (column % 2)),
        'y': s * (0.95 - 0.42 * (column % 3)),
        'z': s * 0.05,
      });
    }
    if (items.isEmpty) return;
    await view.invokeMethod('addItems', {
      'id': sceneId,
      'tag': 'photos',
      'items': items,
    });
    Sfx.play('pop');
    setState(() => _photosShown = true);
  }

  Future<void> _reset() async {
    _storyTimer?.cancel();
    await _view?.invokeMethod('clear');
    await _view?.invokeMethod('showPlanes', true);
    setState(() {
      _sceneId = null;
      _storyPlaying = false;
      _ornamentIds.clear();
      _photosShown = false;
      _selectedId = null;
      _scales.clear();
      _yaws.clear();
      _decorating = _decoration == null;
    });
    if (_decoration != null) {
      await _armScene();
    } else {
      await _armOrnament();
    }
  }

  /// Removes the selected ornament, or the newest one.
  Future<void> _undoOrnament() async {
    if (_ornamentIds.isEmpty) return;
    final id = _ornamentIds.contains(_selectedId)
        ? _selectedId!
        : _ornamentIds.last;
    _ornamentIds.remove(id);
    await _view?.invokeMethod('remove', {'id': id});
    setState(() {
      _selectedId = _ornamentIds.isNotEmpty ? _ornamentIds.last : _sceneId;
    });
  }

  double get _pixelRatio => MediaQuery.devicePixelRatioOf(context);

  /// Places at the ring in the middle of the view.
  void _placeAtCentre() {
    final size = MediaQuery.sizeOf(context);
    setState(() => _error = null);
    _view?.invokeMethod('tap', {
      'x': size.width / 2 * _pixelRatio,
      'y': size.height / 2 * _pixelRatio,
    });
  }

  /// True while a tap would put something new down.
  bool get _placing => (_decoration != null && _sceneId == null) || _decorating;

  void _onTap(TapUpDetails details) {
    setState(() => _error = null);
    _view?.invokeMethod('tap', {
      'x': details.localPosition.dx * _pixelRatio,
      'y': details.localPosition.dy * _pixelRatio,
    });
  }

  void _onGestureStart(ScaleStartDetails details) {
    final id = _selectedId;
    if (id == null) return;
    _gestureScale = _scales[id] ?? 1;
    _gestureYaw = _yaws[id] ?? 0;
  }

  void _onGestureUpdate(ScaleUpdateDetails details) {
    final id = _selectedId;
    if (id == null) return;
    if (details.pointerCount >= 2) {
      // Pinch to resize, twist to turn.
      _applyTransform(
        id,
        _gestureScale * details.scale,
        _gestureYaw - details.rotation * 180 / math.pi,
      );
      return;
    }
    // One finger drags it across the floor. Thirty times a second is plenty.
    final now = DateTime.now();
    if (now.difference(_lastMove) < const Duration(milliseconds: 33)) return;
    _lastMove = now;
    _view?.invokeMethod('move', {
      'id': id,
      'x': details.localFocalPoint.dx * _pixelRatio,
      'y': details.localFocalPoint.dy * _pixelRatio,
    });
  }

  void _applyTransform(int id, double scale, double yaw) {
    _scales[id] = scale.clamp(0.3, 5.0);
    _yaws[id] = yaw;
    _view?.invokeMethod('transform', {
      'id': id,
      'scale': _scales[id],
      'yaw': yaw,
    });
  }

  void _nudge({double scale = 1, double yaw = 0}) {
    final id = _selectedId;
    if (id == null) return;
    HapticFeedback.selectionClick();
    _applyTransform(id, (_scales[id] ?? 1) * scale, (_yaws[id] ?? 0) + yaw);
  }

  /// Smaller, bigger and turn buttons for the selected thing.
  Widget _adjustButtons() {
    final on = _selectedId != null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Smaller',
          visualDensity: VisualDensity.compact,
          onPressed: on ? () => _nudge(scale: 1 / 1.2) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        IconButton(
          tooltip: 'Bigger',
          visualDensity: VisualDensity.compact,
          onPressed: on ? () => _nudge(scale: 1.2) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
        IconButton(
          tooltip: 'Turn',
          visualDensity: VisualDensity.compact,
          onPressed: on ? () => _nudge(yaw: 30) : null,
          icon: const Icon(Icons.rotate_right),
        ),
      ],
    );
  }

  Future<void> _takePhoto() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _view?.invokeMethod<Uint8List>('snapshot');
      if (png != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PhotoScreen(
              png: png,
              title: _decoration?.name,
              team:
                  _decoration?.team ??
                  widget.services.decorations.items.firstOrNull?.team,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = "The photo couldn't be taken.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _hint {
    final decoration = _decoration;
    if (_error != null) return _error!;
    if (_speech != null) return '“${_speech!}”';
    if (decoration != null && _sceneId == null) {
      return _planeFound
          ? 'Aim the gold ring at the foot of ${decoration.name}, then tap '
                '"Place here" (or tap the spot)'
          : 'Move the phone slowly so it can find the floor or table, then tap at the foot of '
                '${decoration.name}';
    }
    if (_decorating) {
      return _ornamentIds.isEmpty
          ? 'Aim the gold ring and tap "Place here", or tap a surface'
          : 'Tap to add more. Drag to move, pinch to resize, twist to turn. '
                'Tap an ornament and it answers.';
    }
    return 'Walk around it. The labels turn to face you and resize as you '
        'move. Drag, pinch or twist to adjust.';
  }

  @override
  Widget build(BuildContext context) {
    final availability = _availability;
    if (availability == null) {
      return const Scaffold(
        backgroundColor: kPineDeep,
        body: Center(child: CircularProgressIndicator(color: kCream)),
      );
    }
    if (!_viewReady) return _unavailable(availability);

    final decoration = _decoration;
    return Scaffold(
      backgroundColor: kPineDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PlatformViewLink(
            viewType: _viewType,
            surfaceFactory: (context, controller) => AndroidViewSurface(
              controller: controller as AndroidViewController,
              gestureRecognizers:
                  const <Factory<OneSequenceGestureRecognizer>>{},
              hitTestBehavior: PlatformViewHitTestBehavior.opaque,
            ),
            onCreatePlatformView: (params) {
              return PlatformViewsService.initExpensiveAndroidView(
                  id: params.id,
                  viewType: _viewType,
                  layoutDirection: TextDirection.ltr,
                  onFocus: () => params.onFocusChanged(true),
                )
                ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
                ..addOnPlatformViewCreatedListener(_onViewCreated)
                ..create();
            },
          ),
          // Touches are read here and passed on, so one finger drags, two
          // fingers resize and turn, and a tap places or selects.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTap,
            onScaleStart: _onGestureStart,
            onScaleUpdate: _onGestureUpdate,
          ),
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
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          decoration?.name ?? '3D ornaments',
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
                      if (_sceneId != null || _ornamentIds.isNotEmpty)
                        FilledButton.tonal(
                          onPressed: _reset,
                          child: const Text('Start over'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      _hint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  if (_placing && _aimOk) ...[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _placeAtCentre,
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: const Text('Place here'),
                    ),
                  ],
                  const Spacer(),
                  _panel(decoration),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(Decor? decoration) {
    final List<Widget> children;
    if (decoration != null && _sceneId == null) {
      children = [
        const Text(
          'How big is the real decoration?',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        SegmentedButton<_SceneSize>(
          showSelectedIcon: false,
          segments: [
            for (final size in _SceneSize.values)
              ButtonSegment(
                value: size,
                label: Text(size.label, style: const TextStyle(fontSize: 12.5)),
              ),
          ],
          selected: {_size},
          onSelectionChanged: (selection) {
            setState(() => _size = selection.first);
            _armScene();
          },
        ),
      ];
    } else if (_decorating) {
      children = [
        OrnamentPicker(
          selected: _ornament,
          onSelect: (o) {
            setState(() => _ornament = o);
            _armOrnament();
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              onPressed: _ornamentIds.isEmpty ? null : _undoOrnament,
              icon: const Icon(Icons.delete_outline),
            ),
            _adjustButtons(),
            const Spacer(),
            IconButton.filled(
              tooltip: 'Take photo',
              onPressed: _busy ? null : _takePhoto,
              icon: const Icon(Icons.photo_camera),
            ),
            const Spacer(),
            if (decoration != null)
              TextButton(
                onPressed: () => _setDecorating(false),
                child: const Text('Done'),
              )
            else
              const SizedBox(width: 56),
          ],
        ),
      ];
    } else {
      children = [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: _storyPlaying ? null : _playStory,
                icon: const Icon(Icons.play_arrow, size: 20),
                label: const Text('How it was made'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => _setDecorating(true),
              icon: const GlyphIcon(Glyph.star, size: 18),
              label: const Text('Decorate'),
            ),
            IconButton(
              tooltip: 'Take photo',
              onPressed: _busy ? null : _takePhoto,
              icon: const Icon(Icons.photo_camera_outlined),
            ),
          ],
        ),
        Row(
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Text('Adjust the labels', style: TextStyle(fontSize: 13)),
            ),
            if (decoration != null && decoration.making.isNotEmpty)
              IconButton(
                tooltip: 'Making-of photos',
                visualDensity: VisualDensity.compact,
                isSelected: _photosShown,
                onPressed: _togglePhotos,
                icon: const Icon(Icons.photo_library_outlined),
                selectedIcon: const Icon(Icons.photo_library),
              ),
            const Spacer(),
            _adjustButtons(),
          ],
        ),
      ];
    }
    // On a tablet the panel stays a comfortable width.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          color: kCream,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _unavailable(String availability) {
    final canInstall =
        availability == 'SUPPORTED_NOT_INSTALLED' ||
        availability == 'SUPPORTED_APK_TOO_OLD';
    final message = switch (availability) {
      'NOT_ANDROID' => '3D AR is only built for Android so far.',
      'UNSUPPORTED_DEVICE_NOT_CAPABLE' =>
        "This phone doesn't support Google's ARCore, so 3D AR can't run on it. "
            'The effects on the main camera screen work on every phone.',
      'SUPPORTED_NOT_INSTALLED' || 'SUPPORTED_APK_TOO_OLD' => '3D AR needs "Google Play Services for AR". Install or update it, then open 3D AR again.',
      _ => "3D AR couldn't start on this phone ($availability).",
    };
    return Scaffold(
      appBar: AppBar(title: const Text('3D AR')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              if (canInstall)
                FilledButton(
                  onPressed: _installArCore,
                  child: const Text('Install from Google Play'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
