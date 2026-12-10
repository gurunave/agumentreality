import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/decoration.dart';

const String kSeedAsset = 'assets/decorations/decorations.json';

class DecorationData {
  const DecorationData({required this.categories, required this.decorations});

  final List<String> categories;
  final List<Decor> decorations;

  factory DecorationData.fromJson(Map<String, dynamic> json) => DecorationData(
    categories: [
      for (final c in (json['categories'] ?? const []) as List) c as String,
    ],
    decorations: [
      for (final d in (json['decorations'] ?? const []) as List)
        Decor.fromJson(d as Map<String, dynamic>),
    ],
  );
}

/// The list of decorations. It starts from the bundled JSON file and keeps
/// edits made in the app in a file on the phone.
class DecorationStore extends ChangeNotifier {
  List<String> categories = const [];
  List<Decor> _items = [];
  File? _file;

  List<Decor> get items => List.unmodifiable(_items);

  Decor? byId(String id) {
    for (final d in _items) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<void> load() async {
    final seed = DecorationData.fromJson(
      jsonDecode(await rootBundle.loadString(kSeedAsset))
          as Map<String, dynamic>,
    );
    categories = seed.categories;
    _items = [...seed.decorations];

    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/decorations.json');
    if (await _file!.exists()) {
      try {
        final saved = DecorationData.fromJson(
          jsonDecode(await _file!.readAsString()) as Map<String, dynamic>,
        );
        // Edits made in the app win, but reference photos always come from
        // the bundled file so new photos show up after an app update.
        final seedById = {for (final d in seed.decorations) d.id: d};
        _items = [
          for (final d in saved.decorations)
            seedById.containsKey(d.id)
                ? Decor.fromJson({
                    ...d.toJson(),
                    'photos': seedById[d.id]!.photos,
                  })
                : d,
        ];
      } catch (e) {
        debugPrint(
          'Could not read saved decorations, using the bundled list: $e',
        );
      }
    }
    notifyListeners();
  }

  Future<void> save(Decor decoration) async {
    final index = _items.indexWhere((d) => d.id == decoration.id);
    if (index >= 0) {
      _items[index] = decoration;
    } else {
      _items.add(decoration);
    }
    await _persist();
  }

  Future<void> remove(String id) async {
    _items.removeWhere((d) => d.id == id);
    await _persist();
  }

  Map<String, dynamic> exportJson() => {
    'categories': categories,
    'decorations': [for (final d in _items) d.toJson()],
  };

  /// Adds the decorations in [data], replacing any with the same id.
  Future<void> importData(DecorationData data) async {
    for (final d in data.decorations) {
      final index = _items.indexWhere((e) => e.id == d.id);
      if (index >= 0) {
        _items[index] = d;
      } else {
        _items.add(d);
      }
    }
    await _persist();
  }

  String newId() => 'decor-${DateTime.now().millisecondsSinceEpoch}';

  Future<void> _persist() async {
    notifyListeners();
    await _file?.writeAsString(jsonEncode(exportJson()));
  }
}
