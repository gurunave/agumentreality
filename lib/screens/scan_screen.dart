import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../app_services.dart';
import '../models/decoration.dart';
import '../services/matcher.dart';
import '../theme.dart';
import '../widgets/camera_feed.dart';
import '../widgets/materials_view.dart';
import '../widgets/reticle.dart';
import 'decorations_screen.dart';
import 'detail_screen.dart';

/// Home screen: live camera with an info card over the recognised decoration.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.services, this.feedBuilder});

  final AppServices services;
  final FeedBuilder? feedBuilder;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MatchSmoother _smoother = MatchSmoother();
  String? _shownId;
  double _score = 0;

  /// The camera is released while another screen is on top, because the
  /// teach screen needs it.
  bool _cameraOn = true;

  void _onEmbedding(Float32List embedding) {
    final candidate = bestMatch(embedding, widget.services.references.all);
    final shown = _smoother.add(
      candidate != null && candidate.accepted ? candidate.id : null,
    );
    if (!mounted) return;
    if (shown != _shownId || (candidate != null && candidate.id == shown)) {
      setState(() {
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
    });
    _smoother.reset();
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() => _cameraOn = true);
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
        ]),
        builder: (context, _) {
          final shown = _shownId == null
              ? null
              : services.decorations.byId(_shownId!);
          final nothingTaught = services.references.isEmpty;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (_cameraOn)
                widget.feedBuilder?.call(_onEmbedding) ??
                    CameraFeed(
                      embedder: services.embedder,
                      onEmbedding: _onEmbedding,
                    )
              else
                const ColoredBox(color: kPineDeep),
              Reticle(
                color: shown != null ? const Color(0xFF7CE3A1) : Colors.white70,
              ),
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
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                _open(DecorationsScreen(services: services)),
                            icon: const Icon(Icons.list_alt),
                            label: const Text('Decorations'),
                          ),
                        ],
                      ),
                      const Spacer(),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        switchInCurve: Curves.easeOutCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.15),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: shown != null
                            ? _InfoCard(
                                key: ValueKey(shown.id),
                                decoration: shown,
                                score: _score,
                                onTap: () => _open(
                                  DetailScreen(
                                    services: services,
                                    decorationId: shown.id,
                                  ),
                                ),
                              )
                            : _Hint(
                                key: ValueKey(nothingTaught),
                                text: nothingTaught
                                    ? 'The camera has not been taught any decoration yet. '
                                          'Open Decorations, pick one and tap "Teach the camera".'
                                    : 'Point the camera at a decoration',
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
  const _Hint({super.key, required this.text});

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
