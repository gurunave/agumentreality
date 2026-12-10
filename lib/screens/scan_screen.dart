import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../ar/ar_scene.dart';
import '../ar/glyphs.dart';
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
  Glyph _ornament = kOrnaments.first;
  late final List<Sticker> _stickers = [...widget.initialStickers];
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
    if (widget.tracker == null) _tracker.dispose();
    super.dispose();
  }

  void _applySettings() {
    final settings = widget.services.settings;
    if (_tracker.enabled != settings.steady) _tracker.enabled = settings.steady;
    if (settings.arEffects && settings.steady && _cameraOn) {
      _tracker.start();
    } else {
      _tracker.stop();
    }
  }

  void _onEmbedding(Float32List embedding) {
    final candidate = bestMatch(embedding, widget.services.references.all);
    final shown = _smoother.add(
      candidate != null && candidate.accepted ? candidate.id : null,
    );
    if (!mounted) return;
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

  void _placeOrnament(Offset screenPosition, Size size) {
    final random = math.Random();
    HapticFeedback.selectionClick();
    setState(() {
      _stickers.add(
        Sticker(
          glyph: _ornament,
          position: _tracker.toWorld(screenPosition, size),
          size: 58 + random.nextDouble() * 16,
          rotation: (random.nextDouble() - 0.5) * 0.4,
        ),
      );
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
      await _open(PhotoScreen(png: data.buffer.asUint8List()));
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
          case 'clear':
            setState(_stickers.clear);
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
                          _placeOrnament(details.localPosition, size),
                    ),
                  if (still == null)
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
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
                            if (_decorating)
                              _DecoratePanel(
                                selected: _ornament,
                                onSelect: (g) => setState(() => _ornament = g),
                                canUndo: _stickers.isNotEmpty,
                                onUndo: () => setState(_stickers.removeLast),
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
                                            text: nothingTaught
                                                ? 'The camera has not been taught any decoration yet. '
                                                      'Open the list, pick one and tap "Teach the camera".'
                                                : 'Point the camera at a decoration',
                                          ),
                                          const SizedBox(height: 10),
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
                                          FilledButton.tonalIcon(
                                            onPressed: () => _open(
                                              Ar3dScreen(services: services),
                                            ),
                                            icon: const Icon(Icons.view_in_ar),
                                            label: const Text('3D ornaments'),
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
                                        onDecorate: () =>
                                            setState(() => _decorating = true),
                                        on3d: () => _open(
                                          Ar3dScreen(
                                            services: services,
                                            decorationId: shown.id,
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
    required this.onTap,
  });

  final Decor decoration;
  final double score;
  final bool storyPlaying;
  final VoidCallback onStory;
  final VoidCallback onDecorate;
  final VoidCallback on3d;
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
                        '${(score * 100).round()}% match',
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
    required this.busy,
    required this.onPhoto,
    required this.onDone,
  });

  final Glyph selected;
  final ValueChanged<Glyph> onSelect;
  final bool canUndo;
  final VoidCallback onUndo;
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
            'Pick an ornament, then tap where it should go',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final g in kOrnaments)
                GestureDetector(
                  onTap: () => onSelect(g),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: g == selected
                          ? kPine.withValues(alpha: 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: g == selected ? kPine : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: GlyphIcon(g, size: 32),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: canUndo ? onUndo : null,
                child: const Text('Undo'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: busy ? null : onPhoto,
                icon: const Icon(Icons.photo_camera),
                label: Text(busy ? 'Saving…' : 'Take photo'),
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
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return _Pill(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 15),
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
