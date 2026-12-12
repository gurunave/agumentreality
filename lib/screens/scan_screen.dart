import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../config.dart';
import '../ar/ar_scene.dart';
import '../ar/glyphs.dart';
import '../ar/models3d.dart';
import '../ar/reactions.dart';
import '../widgets/ornament_picker.dart';
import '../ar/motion.dart';
import '../models/decoration.dart';
import '../services/matcher.dart';
import '../theme.dart';
import '../widgets/camera_feed.dart';
import '../widgets/materials_view.dart';
import '../widgets/reticle.dart';
import 'ar3d_screen.dart';
import 'decorations_screen.dart';
import 'detail_screen.dart';
import 'making_screen.dart';
import 'photo_screen.dart';

/// Home screen: live camera with AR effects over the recognised decoration.
class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.services,
    this.feedBuilder,
    this.tracker,
    this.initialStickers = const [],
    this.startDecorating = false,
    this.startStory = false,
  });

  final AppServices services;
  final FeedBuilder? feedBuilder;

  /// Supplied by preview renders; the app creates its own.
  final MotionTracker? tracker;
  final List<Sticker> initialStickers;
  final bool startDecorating;
  final bool startStory;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MatchSmoother _smoother = MatchSmoother();
  final GlobalKey<CameraFeedState> _feedKey = GlobalKey();
  final GlobalKey _sceneKey = GlobalKey();
  late final MotionTracker _tracker = widget.tracker ?? MotionTracker();
  String? _shownId;
  double _score = 0;

  /// The camera is released while another screen is on top, because the
  /// teach screen needs it.
  bool _cameraOn = true;

  late bool _decorating = widget.startDecorating;
  Ornament3d _ornament = kOrnaments3d.first;
  late final List<Sticker> _stickers = [...widget.initialStickers];

  /// The ornament that drags, pinches and the buttons act on.
  int? _selected;
  double _gestureSize = 64;
  double _gestureRotation = 0;
  Offset _gestureGrip = Offset.zero;

  /// A decoration chosen from the list when the camera can't recognise it.
  bool _manual = false;

  /// How close the best guess is to counting as a match (0..1), and when
  /// the camera last had nothing to show, for the scanning tips.
  double _closeness = 0;
  DateTime _searchingSince = DateTime.now();
  bool _tabletChecked = false;
  bool _tip = false;
  bool _landscape = false;

  bool _demo = false;
  Timer? _demoTimer;
  List<String> _demoIds = const [];
  int _demoIndex = 0;
  bool? _musicOn;
  int _reactTrigger = 0;
  int? _reactSticker;
  String? _speech;
  late int _storyTrigger = widget.startStory ? 1 : 0;
  late bool _storyPlaying = widget.startStory;

  /// A photo being combined with the effects, shown in place of the camera.
  ImageProvider? _still;
  bool _takingPhoto = false;

  @override
  void initState() {
    super.initState();
    widget.services.settings.addListener(_applySettings);
    _applySettings();
  }

  @override
  void dispose() {
    widget.services.settings.removeListener(_applySettings);
    _demoTimer?.cancel();
    if (widget.tracker == null) _tracker.dispose();
    super.dispose();
  }

  void _applySettings() {
    final settings = widget.services.settings;
    final steady = settings.steady && !_landscape;
    if (_tracker.enabled != steady) _tracker.enabled = steady;
    if (settings.arEffects && steady && _cameraOn) {
      _tracker.start();
    } else {
      _tracker.stop();
    }
    final music = settings.music && !settings.muted;
    if (Sfx.muted != settings.muted) {
      Sfx.muted = settings.muted;
      if (settings.muted) Sfx.stop();
    }
    if (_musicOn != music) {
      _musicOn = music;
      Sfx.music(music);
    }
  }

  /// Lets the user pick the decoration when the camera can't.
  Future<void> _chooseByHand() async {
    final items = widget.services.decorations.items;
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Which decoration is this?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            for (final d in items)
              ListTile(
                title: Text(d.name),
                subtitle: Text(d.category),
                onTap: () => Navigator.of(context).pop(d.id),
              ),
          ],
        ),
      ),
    );
    final d = id == null ? null : widget.services.decorations.byId(id);
    if (d == null || !mounted) return;
    _tracker.reset();
    Sfx.play('sparkle');
    if (widget.services.settings.narration) Sfx.speak(narrationFor(d));
    setState(() {
      _manual = true;
      _shownId = d.id;
      _score = 1;
      _storyPlaying = false;
    });
  }

  void _scanAgain() {
    Sfx.stop();
    _smoother.reset();
    _searchingSince = DateTime.now();
    setState(() {
      _manual = false;
      _shownId = null;
      _closeness = 0;
      _storyPlaying = false;
    });
  }

  /// Visitor mode hides everything that changes data. Leaving it asks first,
  /// so a visitor doesn't switch it off by accident.
  Future<void> _toggleVisitor() async {
    final settings = widget.services.settings;
    if (!settings.visitor) {
      await settings.update(visitor: true);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave visitor mode?'),
        content: const Text(
          'Editing, teaching and deleting become available again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true) await settings.update(visitor: false);
  }

  /// What to tell someone who is scanning and not getting a match.
  String _scanHint(bool nothingTaught, bool visitor) {
    if (nothingTaught) {
      return visitor
          ? 'No decoration has been taught to the camera yet.'
          : 'The camera has not been taught any decoration yet. '
                'Open the list, pick one and tap "Teach the camera".';
    }
    final waited = DateTime.now().difference(_searchingSince).inSeconds;
    if (waited < 8) {
      return _closeness > 0.75
          ? 'Almost there, hold steady'
          : 'Point the camera at a decoration';
    }
    if (_closeness > 0.75) {
      return 'Nearly recognised. Fill the frame with the decoration and '
          'hold steady.';
    }
    return 'Not recognised yet. Move closer, try more light, or choose it '
        'from the list below.';
  }

  // ---- Demo mode: the whole show plays by itself, for an audience.

  void _startDemo() {
    final services = widget.services;
    final items = services.decorations.items;
    if (items.isEmpty) return;
    if (!services.settings.arEffects) services.settings.update(arEffects: true);
    // With a decoration in view the show stays on it; otherwise it tours
    // every decoration in the list.
    _demoIds = _shownId != null ? [_shownId!] : [for (final d in items) d.id];
    _demoIndex = 0;
    setState(() {
      _demo = true;
      _decorating = false;
    });
    _demoShow();
  }

  void _stopDemo() {
    _demoTimer?.cancel();
    Sfx.stop();
    _smoother.reset();
    setState(() {
      _demo = false;
      _stickers.clear();
      _selected = null;
      _reactSticker = null;
      _shownId = null;
      _storyPlaying = false;
    });
  }

  void _demoAfter(double seconds, VoidCallback next) {
    _demoTimer?.cancel();
    _demoTimer = Timer(Duration(milliseconds: (seconds * 1000).round()), () {
      if (mounted && _demo) next();
    });
  }

  /// Act 1: labels, snow and the eco bubble appear and the story is read.
  void _demoShow() {
    final d = widget.services.decorations.byId(
      _demoIds[_demoIndex % _demoIds.length],
    );
    if (d == null) return _stopDemo();
    _tracker.reset();
    setState(() {
      _stickers.clear();
      _selected = null;
      _reactSticker = null;
      _shownId = d.id;
      _score = 1;
      _storyPlaying = false;
    });
    Sfx.play('sparkle');
    final words = narrationFor(d);
    Sfx.speak(words);
    // Roughly the time it takes to read the story aloud.
    _demoAfter((4 + words.length / 14).clamp(7, 22).toDouble(), _demoStory);
  }

  /// Act 2: the raw materials turn into the decoration.
  void _demoStory() {
    Sfx.play('whoosh');
    setState(() {
      _storyTrigger++;
      _storyPlaying = true;
    });
    _demoAfter(kStorySeconds + 1.5, () => _demoOrnament(0));
  }

  /// Act 3: ornaments drop in one by one, then one of them speaks.
  void _demoOrnament(int n) {
    const spots = [
      Offset(0.2, 0.3),
      Offset(0.82, 0.36),
      Offset(0.17, 0.62),
      Offset(0.84, 0.66),
    ];
    const cast = ['santa', 'reindeer', 'snowman', 'gifts', 'penguin', 'angel'];
    final size = MediaQuery.sizeOf(context);
    if (n < spots.length) {
      final model = cast[(n + _demoIndex) % cast.length];
      Sfx.play('pop');
      setState(() {
        _stickers.add(
          Sticker(
            model: model,
            position: Offset(
              spots[n].dx * size.width,
              spots[n].dy * size.height,
            ),
            size: 92,
          ),
        );
      });
      return _demoAfter(0.8, () => _demoOrnament(n + 1));
    }
    final reaction = reactionFor(_stickers.first.model, null);
    Sfx.react(reaction);
    setState(() {
      _reactSticker = 0;
      _speech = reaction.line;
      _reactTrigger++;
    });
    _demoAfter(6, () {
      _demoIndex++;
      _demoShow();
    });
  }

  void _onEmbedding(Float32List embedding) {
    final candidate = bestMatch(embedding, widget.services.references.all);
    final shown = _smoother.add(
      candidate != null && candidate.accepted ? candidate.id : null,
    );
    if (!mounted || _demo || _manual) return;
    final closeness = candidate == null
        ? 0.0
        : (candidate.score / kMatchThreshold).clamp(0.0, 1.0);
    if (shown == null && (closeness - _closeness).abs() > 0.04) {
      setState(() => _closeness = closeness);
    }
    if (shown == null && _shownId != null) _searchingSince = DateTime.now();
    final tip =
        shown == null &&
        DateTime.now().difference(_searchingSince).inSeconds >= 8;
    if (tip != _tip) setState(() => _tip = tip);
    if (shown != null && shown != _shownId) {
      // A decoration was just recognised: chime and tell its story.
      Sfx.play('sparkle');
      final d = widget.services.decorations.byId(shown);
      if (d != null && widget.services.settings.narration) {
        Sfx.speak(narrationFor(d));
      }
    }
    if (shown != _shownId || (candidate != null && candidate.id == shown)) {
      // Effects are laid out for the framing at the moment of recognition,
      // so that is where motion tracking starts from. Ornaments already
      // placed keep their positions.
      if (shown != _shownId && shown != null && _stickers.isEmpty) {
        _tracker.reset();
      }
      setState(() {
        if (shown != _shownId) _storyPlaying = false;
        _shownId = shown;
        if (candidate != null && candidate.id == shown) {
          _score = candidate.score;
        }
      });
    }
  }

  Future<void> _open(Widget screen) async {
    if (_demo) _stopDemo();
    Sfx.stop();
    _manual = false;
    _searchingSince = DateTime.now();
    setState(() {
      _cameraOn = false;
      _shownId = null;
      _storyPlaying = false;
    });
    _smoother.reset();
    _tracker.stop();
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (!mounted) return;
    setState(() => _cameraOn = true);
    _tracker.reset();
    _applySettings();
  }

  /// A tap on an ornament picks it; a tap anywhere else adds a new one.
  void _onDecorateTap(Offset screenPosition, Size size) {
    final world = _tracker.toWorld(screenPosition, size);
    HapticFeedback.selectionClick();
    for (var i = _stickers.length - 1; i >= 0; i--) {
      final s = _stickers[i];
      if ((s.position - world).distance < s.size * 0.6) {
        final reaction = reactionFor(
          s.model,
          _shownId == null ? null : widget.services.decorations.byId(_shownId!),
        );
        Sfx.react(reaction);
        setState(() {
          _selected = i;
          _reactSticker = i;
          _speech = reaction.line;
          _reactTrigger++;
        });
        return;
      }
    }
    final random = math.Random();
    Sfx.play('pop');
    setState(() {
      _stickers.add(
        Sticker(
          model: _ornament.id,
          position: world,
          size:
              (58 + random.nextDouble() * 16) *
              (_ornament.size / 0.2).clamp(1.0, 1.7),
          rotation: (random.nextDouble() - 0.5) * 0.2,
        ),
      );
      _selected = _stickers.length - 1;
    });
  }

  Sticker? get _selectedSticker {
    final i = _selected;
    return i != null && i < _stickers.length ? _stickers[i] : null;
  }

  void _onDecorateGestureStart(ScaleStartDetails details, Size size) {
    final s = _selectedSticker;
    if (s == null) return;
    _gestureSize = s.size;
    _gestureRotation = s.rotation;
    // Keep hold of it where the finger landed, so it doesn't jump.
    _gestureGrip = s.position - _tracker.toWorld(details.localFocalPoint, size);
  }

  /// One finger moves the picked ornament; two fingers resize and turn it.
  void _onDecorateGesture(ScaleUpdateDetails details, Size size) {
    final s = _selectedSticker;
    if (s == null) return;
    setState(() {
      _stickers[_selected!] = details.pointerCount >= 2
          ? s.copyWith(
              size: (_gestureSize * details.scale).clamp(24.0, 320.0),
              rotation: _gestureRotation + details.rotation,
            )
          : s.copyWith(
              position:
                  _tracker.toWorld(details.localFocalPoint, size) +
                  _gestureGrip,
            );
    });
  }

  void _nudgeSticker({double scale = 1, double turn = 0}) {
    final s = _selectedSticker;
    if (s == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _stickers[_selected!] = s.copyWith(
        size: (s.size * scale).clamp(24.0, 320.0),
        rotation: s.rotation + turn,
      );
    });
  }

  void _removeSticker() {
    if (_stickers.isEmpty) return;
    setState(() {
      _stickers.removeAt(
        _selectedSticker != null ? _selected! : _stickers.length - 1,
      );
      _selected = _stickers.isEmpty ? null : _stickers.length - 1;
      _reactSticker = null;
    });
  }

  Future<void> _takePhoto() async {
    if (_takingPhoto) return;
    setState(() => _takingPhoto = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (widget.feedBuilder == null) {
        final jpeg = await _feedKey.currentState?.takePhoto();
        if (jpeg == null) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text("The photo couldn't be taken. Try again."),
            ),
          );
          return;
        }
        final photo = MemoryImage(jpeg);
        if (!mounted) return;
        await precacheImage(photo, context);
        if (!mounted) return;
        setState(() => _still = photo);
      }
      // Let the still photo and the effects paint together, then copy them.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _sceneKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null || !mounted) return;
      final services = widget.services;
      final inPhoto = _shownId == null
          ? null
          : services.decorations.byId(_shownId!);
      final items = services.decorations.items;
      await _open(
        PhotoScreen(
          png: data.buffer.asUint8List(),
          title: inPhoto?.name,
          team: inPhoto?.team ?? (items.isEmpty ? null : items.first.team),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text("The photo couldn't be saved. $e")),
      );
    } finally {
      if (mounted) {
        setState(() {
          _still = null;
          _takingPhoto = false;
        });
      }
    }
  }

  Widget _menu() {
    final settings = widget.services.settings;
    return PopupMenuButton<String>(
      tooltip: 'Effects',
      onSelected: (value) {
        switch (value) {
          case 'ar':
            settings.update(arEffects: !settings.arEffects);
          case 'steady':
            settings.update(steady: !settings.steady);
          case 'recentre':
            _tracker.reset();
          case 'music':
            settings.update(music: !settings.music);
          case 'narration':
            settings.update(narration: !settings.narration);
            if (settings.narration == false) Sfx.stop();
          case 'demo':
            _demo ? _stopDemo() : _startDemo();
          case 'visitor':
            _toggleVisitor();
          case 'clear':
            setState(() {
              _stickers.clear();
              _selected = null;
            });
        }
      },
      itemBuilder: (context) => [
        CheckedPopupMenuItem(
          value: 'ar',
          checked: settings.arEffects,
          child: const Text('AR effects'),
        ),
        CheckedPopupMenuItem(
          value: 'steady',
          checked: settings.steady,
          enabled: settings.arEffects,
          child: const Text('Keep effects on the object'),
        ),
        const PopupMenuItem(
          value: 'recentre',
          child: Text('Re-centre effects'),
        ),
        CheckedPopupMenuItem(
          value: 'music',
          checked: settings.music,
          child: const Text('Christmas music'),
        ),
        CheckedPopupMenuItem(
          value: 'narration',
          checked: settings.narration,
          child: const Text('Read the eco story aloud'),
        ),
        CheckedPopupMenuItem(
          value: 'visitor',
          checked: settings.visitor,
          child: const Text('Visitor mode'),
        ),
        PopupMenuItem(
          value: 'demo',
          child: Text(_demo ? 'Stop the demo show' : 'Play the demo show'),
        ),
        if (_stickers.isNotEmpty)
          const PopupMenuItem(value: 'clear', child: Text('Remove ornaments')),
      ],
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    return Scaffold(
      backgroundColor: kPineDeep,
      body: ListenableBuilder(
        listenable: Listenable.merge([
          services.decorations,
          services.references,
          services.settings,
        ]),
        builder: (context, _) {
          final shown = _shownId == null
              ? null
              : services.decorations.byId(_shownId!);
          final nothingTaught = services.references.isEmpty;
          final ar = services.settings.arEffects;
          final still = _still;
          return LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final landscape = size.width > size.height;
              if (!_tabletChecked && size.shortestSide > 0) {
                _tabletChecked = true;
                // Tablets may be turned sideways; phones stay upright.
                if (size.shortestSide >= 600) {
                  SystemChrome.setPreferredOrientations(const []);
                }
              }
              // The motion sensor maths assumes an upright device.
              if (_landscape != landscape) {
                _landscape = landscape;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _applySettings();
                });
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  // Everything inside this boundary ends up in photos.
                  RepaintBoundary(
                    key: _sceneKey,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_cameraOn)
                          widget.feedBuilder?.call(_onEmbedding) ??
                              CameraFeed(
                                key: _feedKey,
                                embedder: services.embedder,
                                onEmbedding: _onEmbedding,
                              )
                        else
                          const ColoredBox(color: kPineDeep),
                        if (still != null)
                          Image(image: still, fit: BoxFit.cover),
                        if (ar || _stickers.isNotEmpty)
                          ArScene(
                            tracker: _tracker,
                            decoration: ar ? shown : null,
                            stickers: _stickers,
                            selectedSticker: _decorating ? _selected : null,
                            reactTrigger: _reactTrigger,
                            reactSticker: _reactSticker,
                            speech: _speech,
                            storyTrigger: _storyTrigger,
                            onStoryDone: () {
                              if (mounted) {
                                setState(() => _storyPlaying = false);
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                  if (!_decorating && still == null)
                    IgnorePointer(
                      child: Reticle(
                        color: shown != null
                            ? const Color(0xFF7CE3A1)
                            : Colors.white70,
                      ),
                    ),
                  if (_decorating)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) =>
                          _onDecorateTap(details.localPosition, size),
                      onScaleStart: (details) =>
                          _onDecorateGestureStart(details, size),
                      onScaleUpdate: (details) =>
                          _onDecorateGesture(details, size),
                    ),
                  if (still == null)
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Align(
                          alignment: landscape
                              ? Alignment.centerRight
                              : Alignment.center,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: landscape ? 440 : 560,
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    const _Pill(
                                      child: Text(
                                        'Decor Lens',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      tooltip: services.settings.muted
                                          ? 'Turn sound on'
                                          : 'Silence',
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.black
                                            .withValues(alpha: 0.45),
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () => services.settings.update(
                                        muted: !services.settings.muted,
                                      ),
                                      icon: Icon(
                                        services.settings.muted
                                            ? Icons.volume_off
                                            : Icons.volume_up,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _menu(),
                                    const SizedBox(width: 8),
                                    FilledButton.tonalIcon(
                                      onPressed: () => _open(
                                        DecorationsScreen(services: services),
                                      ),
                                      icon: const Icon(Icons.list_alt),
                                      label: const Text('List'),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                if (_manual && !_demo && !_decorating)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: FilledButton.tonalIcon(
                                      onPressed: _scanAgain,
                                      icon: const Icon(Icons.center_focus_weak),
                                      label: const Text('Scan again'),
                                    ),
                                  ),
                                if (_demo)
                                  FilledButton.tonalIcon(
                                    onPressed: _stopDemo,
                                    icon: const Icon(Icons.stop),
                                    label: const Text('Stop the demo show'),
                                  )
                                else if (_decorating)
                                  _DecoratePanel(
                                    selected: _ornament,
                                    onSelect: (g) =>
                                        setState(() => _ornament = g),
                                    canUndo: _stickers.isNotEmpty,
                                    onUndo: _removeSticker,
                                    onAdjust: _selectedSticker == null
                                        ? null
                                        : _nudgeSticker,
                                    busy: _takingPhoto,
                                    onPhoto: _takePhoto,
                                    onDone: () =>
                                        setState(() => _decorating = false),
                                  )
                                else
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 300),
                                    switchInCurve: Curves.easeOutCubic,
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: SlideTransition(
                                            position: Tween(
                                              begin: const Offset(0, 0.15),
                                              end: Offset.zero,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        ),
                                    child: shown == null
                                        ? Column(
                                            key: ValueKey(nothingTaught),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _Hint(
                                                text: _scanHint(
                                                  nothingTaught,
                                                  services.settings.visitor,
                                                ),
                                                progress: nothingTaught
                                                    ? null
                                                    : _closeness,
                                              ),
                                              const SizedBox(height: 10),
                                              if (services
                                                  .decorations
                                                  .items
                                                  .isNotEmpty) ...[
                                                FilledButton.tonalIcon(
                                                  onPressed: _chooseByHand,
                                                  icon: const Icon(
                                                    Icons.touch_app_outlined,
                                                  ),
                                                  label: const Text(
                                                    'Not recognised? Choose it',
                                                  ),
                                                ),
                                                const SizedBox(height: 8),
                                              ],
                                              FilledButton.tonalIcon(
                                                onPressed: () => setState(
                                                  () => _decorating = true,
                                                ),
                                                icon: const GlyphIcon(
                                                  Glyph.star,
                                                  size: 20,
                                                ),
                                                label: const Text(
                                                  'Decorate the view',
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              FilledButton.icon(
                                                onPressed: _startDemo,
                                                icon: const Icon(
                                                  Icons.play_arrow,
                                                ),
                                                label: const Text(
                                                  'Play the demo show',
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              FilledButton.tonalIcon(
                                                onPressed: () => _open(
                                                  Ar3dScreen(
                                                    services: services,
                                                  ),
                                                ),
                                                icon: const Icon(
                                                  Icons.view_in_ar,
                                                ),
                                                label: const Text(
                                                  '3D ornaments',
                                                ),
                                              ),
                                            ],
                                          )
                                        : ar
                                        ? _ArCard(
                                            key: ValueKey('ar-${shown.id}'),
                                            decoration: shown,
                                            score: _score,
                                            storyPlaying: _storyPlaying,
                                            onStory: () => setState(() {
                                              _storyTrigger++;
                                              _storyPlaying = true;
                                            }),
                                            onDecorate: () => setState(
                                              () => _decorating = true,
                                            ),
                                            on3d: () => _open(
                                              Ar3dScreen(
                                                services: services,
                                                decorationId: shown.id,
                                              ),
                                            ),
                                            onPhotos: (index) => _open(
                                              MakingScreen(
                                                decoration: shown,
                                                start: index,
                                              ),
                                            ),
                                            onTap: () => _open(
                                              DetailScreen(
                                                services: services,
                                                decorationId: shown.id,
                                              ),
                                            ),
                                          )
                                        : _InfoCard(
                                            key: ValueKey(shown.id),
                                            decoration: shown,
                                            score: _score,
                                            onTap: () => _open(
                                              DetailScreen(
                                                services: services,
                                                decorationId: shown.id,
                                              ),
                                            ),
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// The compact card shown with AR effects on: the materials float over the
/// decoration, so the card only names it and offers the actions.
class _ArCard extends StatelessWidget {
  const _ArCard({
    super.key,
    required this.decoration,
    required this.score,
    required this.storyPlaying,
    required this.onStory,
    required this.onDecorate,
    required this.on3d,
    required this.onPhotos,
    required this.onTap,
  });

  final Decor decoration;
  final double score;
  final bool storyPlaying;
  final VoidCallback onStory;
  final VoidCallback onDecorate;
  final VoidCallback on3d;
  final void Function(int index) onPhotos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      decoration.team,
      decoration.location,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Material(
      color: kCream,
      elevation: 8,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          decoration.category.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                            color: kBerry,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          decoration.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: kInk.withValues(alpha: 0.7),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        score >= 1
                            ? 'Chosen by hand'
                            : '${(score * 100).round()}% match',
                        style: TextStyle(
                          fontSize: 11,
                          color: kInk.withValues(alpha: 0.55),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        color: kInk.withValues(alpha: 0.6),
                      ),
                    ],
                  ),
                ],
              ),
              if (decoration.making.isNotEmpty) ...[
                const SizedBox(height: 10),
                MakingStrip(decoration: decoration, onOpen: onPhotos),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: storyPlaying || decoration.materials.isEmpty
                          ? null
                          : onStory,
                      icon: const Icon(Icons.play_arrow, size: 20),
                      label: const Text('How it was made'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: onDecorate,
                    icon: const GlyphIcon(Glyph.star, size: 18),
                    label: const Text('Decorate'),
                  ),
                  IconButton(
                    tooltip: 'Open in 3D AR',
                    onPressed: on3d,
                    icon: const Icon(Icons.view_in_ar),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ornament picker and shutter shown in decorate mode.
class _DecoratePanel extends StatelessWidget {
  const _DecoratePanel({
    required this.selected,
    required this.onSelect,
    required this.canUndo,
    required this.onUndo,
    required this.onAdjust,
    required this.busy,
    required this.onPhoto,
    required this.onDone,
  });

  final Ornament3d selected;
  final ValueChanged<Ornament3d> onSelect;
  final bool canUndo;
  final VoidCallback onUndo;
  final void Function({double scale, double turn})? onAdjust;
  final bool busy;
  final VoidCallback onPhoto;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: kCream,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Tap to place, tap an ornament and it answers. Drag, pinch and twist to adjust.',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          OrnamentPicker(selected: selected, onSelect: onSelect),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                onPressed: canUndo ? onUndo : null,
                icon: const Icon(Icons.delete_outline),
              ),
              IconButton(
                tooltip: 'Smaller',
                visualDensity: VisualDensity.compact,
                onPressed: onAdjust == null
                    ? null
                    : () => onAdjust!(scale: 1 / 1.2),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              IconButton(
                tooltip: 'Bigger',
                visualDensity: VisualDensity.compact,
                onPressed: onAdjust == null
                    ? null
                    : () => onAdjust!(scale: 1.2),
                icon: const Icon(Icons.add_circle_outline),
              ),
              IconButton(
                tooltip: 'Turn',
                visualDensity: VisualDensity.compact,
                onPressed: onAdjust == null
                    ? null
                    : () => onAdjust!(turn: math.pi / 8),
                icon: const Icon(Icons.rotate_right),
              ),
              const Spacer(),
              IconButton.filled(
                tooltip: 'Take photo',
                onPressed: busy ? null : onPhoto,
                icon: const Icon(Icons.photo_camera),
              ),
              const Spacer(),
              TextButton(onPressed: onDone, child: const Text('Done')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text, this.progress});

  final String text;

  /// How close the camera is to recognising something (0..1), or null to
  /// show no meter.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    return _Pill(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          if (progress != null && progress > 0.05) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: 180,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: const Duration(milliseconds: 300),
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(3),
                  backgroundColor: Colors.white24,
                  color: value > 0.75
                      ? const Color(0xFF7CE3A1)
                      : const Color(0xFFFFD27A),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    super.key,
    required this.decoration,
    required this.score,
    required this.onTap,
  });

  final Decor decoration;
  final double score;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      decoration.team,
      decoration.location,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Material(
      color: kCream,
      elevation: 8,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      decoration.category.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: kBerry,
                      ),
                    ),
                  ),
                  Text(
                    '${(score * 100).round()}% match',
                    style: TextStyle(
                      fontSize: 11,
                      color: kInk.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                decoration.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: kInk.withValues(alpha: 0.7),
                  ),
                ),
              ],
              if (decoration.materials.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Made of',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in decoration.materials.take(6))
                      MaterialChip(material: m),
                    if (decoration.materials.length > 6)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          '+${decoration.materials.length - 6} more',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                EcoMeter(decoration: decoration),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Tap for the full story',
                    style: TextStyle(
                      fontSize: 12,
                      color: kInk.withValues(alpha: 0.6),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: kInk.withValues(alpha: 0.6),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
