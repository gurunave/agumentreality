import 'services/decoration_store.dart';
import 'services/embedder.dart';
import 'services/reference_store.dart';

/// Everything the screens share.
class AppServices {
  AppServices({
    required this.decorations,
    required this.references,
    required this.embedder,
  });

  final DecorationStore decorations;
  final ReferenceStore references;
  final Embedder embedder;

  static Future<AppServices> start() async {
    final decorations = DecorationStore();
    final references = ReferenceStore();
    await decorations.load();
    await references.load();
    final embedder = await Embedder.load();
    final services = AppServices(
      decorations: decorations,
      references: references,
      embedder: embedder,
    );
    // Bundled reference photos are fingerprinted in the background.
    references.loadBundledPhotos(decorations.items, embedder);
    return services;
  }
}
