import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/decoration.dart';
import 'embedder.dart';

/// The fingerprints the camera view is compared against: shots taught in the
/// app (saved on the phone) plus any reference photos bundled with the app.
class ReferenceStore extends ChangeNotifier {
  final Map<String, List<Float32List>> _taught = {};
  final Map<String, List<Float32List>> _bundled = {};
  File? _file;

  Map<String, List<Float32List>> get all {
    final merged = <String, List<Float32List>>{};
    for (final source in [_bundled, _taught]) {
      source.forEach((id, shots) => (merged[id] ??= []).addAll(shots));
    }
    return merged;
  }

  bool get isEmpty =>
      _taught.values.every((s) => s.isEmpty) &&
      _bundled.values.every((s) => s.isEmpty);

  int taughtCount(String id) => _taught[id]?.length ?? 0;
  int totalCount(String id) => taughtCount(id) + (_bundled[id]?.length ?? 0);

  Future<void> load() async {
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/taught_shots.json');
    if (await _file!.exists()) {
      try {
        final json =
            jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        json.forEach((id, shots) {
          _taught[id] = [
            for (final s in shots as List)
              Uint8List.fromList(base64Decode(s as String)).buffer
                  .asFloat32List(),
          ];
        });
      } catch (e) {
        debugPrint('Could not read taught shots: $e');
      }
    }
    notifyListeners();
  }

  /// Fingerprints the reference photos listed in the decoration data.
  Future<void> loadBundledPhotos(
    List<Decor> decorations,
    Embedder embedder,
  ) async {
    _bundled.clear();
    for (final decoration in decorations) {
      for (final photo in decoration.photos) {
        try {
          final data = await rootBundle.load(
            'assets/decorations/photos/$photo',
          );
          final embedding = embedder.embedEncodedImage(
            data.buffer.asUint8List(),
          );
          if (embedding != null) {
            (_bundled[decoration.id] ??= []).add(embedding);
          }
          // Let the UI breathe between photos.
          await Future<void>.delayed(Duration.zero);
        } catch (e) {
          debugPrint('Skipping reference photo $photo: $e');
        }
      }
    }
    notifyListeners();
  }

  Future<void> addTaught(String id, Float32List embedding) async {
    (_taught[id] ??= []).add(Float32List.fromList(embedding));
    await _persist();
  }

  Future<void> removeLastTaught(String id) async {
    final shots = _taught[id];
    if (shots == null || shots.isEmpty) return;
    shots.removeLast();
    await _persist();
  }

  Future<void> clearTaught(String id) async {
    _taught.remove(id);
    await _persist();
  }

  /// Taught shots as JSON, for copying to another device.
  Map<String, dynamic> exportJson() => {
    for (final entry in _taught.entries)
      entry.key: [
        for (final shot in entry.value)
          base64Encode(
            shot.buffer.asUint8List(shot.offsetInBytes, shot.lengthInBytes),
          ),
      ],
  };

  /// Replaces the taught shots of every decoration named in [json].
  Future<void> importJson(Map<String, dynamic> json) async {
    json.forEach((id, shots) {
      _taught[id] = [
        for (final s in shots as List)
          Float32List.fromList(
            Uint8List.fromList(base64Decode(s as String)).buffer
                .asFloat32List(),
          ),
      ];
    });
    await _persist();
  }

  Future<void> _persist() async {
    notifyListeners();
    await _file?.writeAsString(jsonEncode(exportJson()));
  }
}
