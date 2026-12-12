import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Photos taken while a decoration was being made. They are kept as JPEG
/// files in the app's own folder; decorations refer to them by file name.
class MakingPhotos {
  static String? _root;

  /// Call once at start-up.
  static Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/making');
    await folder.create(recursive: true);
    _root = folder.path;
  }

  static File file(String name) => File('${_root ?? '.'}/$name');

  /// Lets the user choose a picture, shrinks it and stores it. Returns the
  /// stored file name, or null if they cancelled or it was not a picture.
  static Future<String?> pickAndImport() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return null;
    return importBytes(await picked.readAsBytes());
  }

  /// Shrinks and stores a picture given as encoded bytes.
  static Future<String?> importBytes(Uint8List bytes) async {
    final jpeg = await compute(_shrink, bytes);
    if (jpeg == null) return null;
    return save(jpeg);
  }

  static Future<String> save(Uint8List jpeg, {String? name}) async {
    final fileName = name ?? 'mk_${DateTime.now().microsecondsSinceEpoch}.jpg';
    await file(fileName).writeAsBytes(jpeg);
    return fileName;
  }

  static Future<void> delete(String name) async {
    try {
      await file(name).delete();
    } catch (_) {
      // Already gone.
    }
  }
}

/// Turns the picture upright and limits it to 1280 px on the long side.
Uint8List? _shrink(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  var image = img.bakeOrientation(decoded);
  if (image.width > 1280 || image.height > 1280) {
    image = image.width >= image.height
        ? img.copyResize(image, width: 1280)
        : img.copyResize(image, height: 1280);
  }
  return img.encodeJpg(image, quality: 85);
}
