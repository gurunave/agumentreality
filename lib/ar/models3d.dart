import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// A 3D ornament visitors can place. The model lives in
/// `assets/models3d/<id>.glb` and its picture in `assets/models3d/thumbs/`.
/// Both are made by `tool/make_models.py`.
class Ornament3d {
  const Ornament3d(this.id, this.label, {this.size = 0.2});

  final String id;
  final String label;

  /// Height in metres when placed in 3D.
  final double size;

  String get model => 'assets/models3d/$id.glb';
  String get thumb => 'assets/models3d/thumbs/$id.png';
}

const List<Ornament3d> kOrnaments3d = [
  Ornament3d('star', 'Star'),
  Ornament3d('bauble', 'Bauble'),
  Ornament3d('tree', 'Tree', size: 0.5),
  Ornament3d('santa', 'Santa', size: 0.35),
  Ornament3d('snowman', 'Snowman', size: 0.35),
  Ornament3d('reindeer', 'Reindeer', size: 0.4),
  Ornament3d('gift', 'Gift', size: 0.25),
  Ornament3d('gifts', 'Gift pile', size: 0.3),
  Ornament3d('bell', 'Bell'),
  Ornament3d('candy', 'Candy cane', size: 0.25),
  Ornament3d('santa_hat', 'Santa hat'),
  Ornament3d('penguin', 'Penguin', size: 0.3),
  Ornament3d('wreath', 'Wreath', size: 0.3),
  Ornament3d('candle', 'Candle', size: 0.22),
  Ornament3d('lantern', 'Lantern', size: 0.28),
  Ornament3d('snowflake', 'Snowflake'),
  Ornament3d('stocking', 'Stocking', size: 0.25),
  Ornament3d('gingerbread', 'Gingerbread', size: 0.22),
  Ornament3d('holly', 'Holly'),
  Ornament3d('snowglobe', 'Snow globe', size: 0.25),
  Ornament3d('angel', 'Angel', size: 0.28),
  Ornament3d('sleigh', 'Sleigh', size: 0.35),
  Ornament3d('drum', 'Drum', size: 0.22),
  Ornament3d('mitten', 'Mitten'),
  Ornament3d('ice_skate', 'Ice skate'),
];

Ornament3d ornamentById(String id) =>
    kOrnaments3d.firstWhere((o) => o.id == id, orElse: () => kOrnaments3d[0]);

/// The raw-material piles the 3D build story can show
/// (`assets/models3d/story_<name>.glb`).
const List<String> kRawModels = [
  'bottle', 'cup', 'paper', 'box', 'can', 'cloth', 'scrap', 'cap', 'tube', //
  'stick', 'cd', 'jar', 'cotton', 'straw', 'yarn', 'carton', 'button',
];

/// Picks the raw-material pile for a material from the words in its name.
String rawModelFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['bottle cap', 'cap', 'lid'])) return 'cap';
  if (has(['egg'])) return 'carton';
  if (has(['roll', 'tube', 'pipe'])) return 'tube';
  if (has(['stick', 'twig', 'wood', 'bamboo', 'skewer', 'branch'])) {
    return 'stick';
  }
  if (has(['cd', 'dvd', 'disc'])) return 'cd';
  if (has(['jar', 'glass'])) return 'jar';
  if (has(['cotton', 'thermocol', 'foam', 'tissue'])) return 'cotton';
  if (has(['straw'])) return 'straw';
  if (has(['wool', 'yarn', 'thread', 'twine', 'jute', 'rope', 'string'])) {
    return 'yarn';
  }
  if (has(['button', 'bead'])) return 'button';
  if (has(['bottle', 'plastic'])) return 'bottle';
  if (has(['cup', 'tumbler'])) return 'cup';
  if (has(['newspaper', 'paper', 'printout', 'magazine', 'book'])) {
    return 'paper';
  }
  if (has(['cardboard', 'carton', 'box', 'board'])) return 'box';
  if (has(['cloth', 'scarf', 'fabric', 'sock', 'shirt', 'ribbon'])) {
    return 'cloth';
  }
  if (has(['can', 'tin', 'metal', 'foil'])) return 'can';
  return 'scrap';
}

/// Decoded ornament pictures for painting on the camera view.
class OrnamentArt {
  static final Map<String, ui.Image> _images = {};
  static Future<void>? _loading;

  static ui.Image? image(String id) => _images[id];

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final o in kOrnaments3d) {
      try {
        final data = await rootBundle.load(o.thumb);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        _images[o.id] = (await codec.getNextFrame()).image;
      } catch (_) {
        // The painter falls back to a drawn star.
      }
    }
  }
}

/// How an ornament moves when it is drawn flat on the camera view.
enum OrnamentMotion { spin, hop, bob, swing }

OrnamentMotion ornamentMotion(String id) => switch (id) {
  'star' || 'snowflake' => OrnamentMotion.spin,
  'santa' ||
  'reindeer' ||
  'gingerbread' ||
  'gift' ||
  'snowman' ||
  'penguin' => OrnamentMotion.hop,
  'angel' ||
  'snowglobe' ||
  'sleigh' ||
  'gifts' ||
  'drum' ||
  'candle' ||
  'tree' => OrnamentMotion.bob,
  _ => OrnamentMotion.swing,
};
