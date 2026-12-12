import 'package:material_ui/material_ui.dart';

import '../models/decoration.dart';
import '../services/making_photos.dart';
import '../theme.dart';

/// Swipe through the photos taken while the decoration was being made.
class MakingScreen extends StatefulWidget {
  const MakingScreen({super.key, required this.decoration, this.start = 0});

  final Decor decoration;
  final int start;

  @override
  State<MakingScreen> createState() => _MakingScreenState();
}

class _MakingScreenState extends State<MakingScreen> {
  late final PageController _pages = PageController(initialPage: widget.start);
  late int _page = widget.start;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.decoration.making;
    return Scaffold(
      backgroundColor: kPineDeep,
      appBar: AppBar(
        backgroundColor: kPineDeep,
        foregroundColor: kCream,
        title: Text('Making of ${widget.decoration.name}'),
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: photos.length,
              onPageChanged: (page) => setState(() => _page = page),
              itemBuilder: (context, index) => InteractiveViewer(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.file(
                      MakingPhotos.file(photos[index]),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text(
                          'This photo is missing.',
                          style: TextStyle(color: kCream),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 20, top: 4),
            child: Text(
              '${_page + 1} of ${photos.length}',
              style: const TextStyle(color: kCream),
            ),
          ),
        ],
      ),
    );
  }
}

/// A sideways strip of small making-of photos. Tapping one opens it large.
class MakingStrip extends StatelessWidget {
  const MakingStrip({
    super.key,
    required this.decoration,
    this.height = 56,
    this.onOpen,
    this.onRemove,
  });

  final Decor decoration;
  final double height;

  /// Called instead of opening the gallery directly (the scan screen needs
  /// to pause its camera first).
  final void Function(int index)? onOpen;
  final void Function(String name)? onRemove;

  @override
  Widget build(BuildContext context) {
    final photos = decoration.making;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) => GestureDetector(
          onTap: () => onOpen != null
              ? onOpen!(index)
              : Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MakingScreen(decoration: decoration, start: index),
                  ),
                ),
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  MakingPhotos.file(photos[index]),
                  width: height * 1.25,
                  height: height,
                  fit: BoxFit.cover,
                  cacheWidth: 320,
                  errorBuilder: (_, _, _) => Container(
                    width: height * 1.25,
                    height: height,
                    color: kInk.withValues(alpha: 0.1),
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
              if (onRemove != null)
                Positioned(
                  right: 0,
                  top: 0,
                  child: GestureDetector(
                    onTap: () => onRemove!(photos[index]),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
