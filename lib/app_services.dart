import 'services/decoration_store.dart';
import 'services/embedder.dart';
import 'services/making_photos.dart';
import 'services/reference_store.dart';
import 'services/settings_store.dart';

/// Everything the screens share.
class AppServices {
  AppServices({
    required this.decorations,
    required this.references,
    required this.embedder,
    SettingsStore? settings,
  }) : settings = settings ?? SettingsStore();

  final DecorationStore decorations;
  final ReferenceStore references;
  final Embedder embedder;
  final SettingsStore settings;

  static Future<AppServices> start() async {
    final decorations = DecorationStore();
    final references = ReferenceStore();
    await MakingPhotos.init();
    await decorations.load();
    await references.load();
    final settings = SettingsStore();
    await settings.load();
    final embedder = await Embedder.load();
    final services = AppServices(
      decorations: decorations,
      references: references,
      embedder: embedder,
      settings: settings,
    );
    // Bundled reference photos are fingerprinted in the background.
    references.loadBundledPhotos(decorations.items, embedder);
    return services;
  }
}
