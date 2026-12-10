import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_services.dart';
import 'decoration_store.dart';

const String kBackupFormat = 'decor-lens-data';
const String kBackupFileName = 'decor-lens-data.json';

/// Everything a second device needs: the decorations (with their materials,
/// label positions and eco headline) and the shots the camera was taught.
String encodeBackup(AppServices services) => jsonEncode({
  'format': kBackupFormat,
  'version': 1,
  ...services.decorations.exportJson(),
  'taught': services.references.exportJson(),
});

/// Reads a backup made by [encodeBackup] and merges it in: decorations with
/// the same id are replaced, and so are their taught shots. Returns a short
/// summary. Throws a [FormatException] when the text is not a backup.
Future<String> restoreBackup(AppServices services, String text) async {
  final Object? json;
  try {
    json = jsonDecode(text);
  } catch (_) {
    throw const FormatException('Not JSON');
  }
  if (json is! Map<String, dynamic> || json['format'] != kBackupFormat) {
    throw const FormatException('Not a Decor Lens data file');
  }
  final data = DecorationData.fromJson(json);
  final taught = (json['taught'] ?? const <String, dynamic>{}) as Map;
  var shots = 0;
  for (final list in taught.values) {
    shots += (list as List).length;
  }
  await services.decorations.importData(data);
  await services.references.importJson(taught.cast<String, dynamic>());
  return 'Loaded ${data.decorations.length} decorations and $shots taught '
      'shots.';
}

/// Opens the share sheet with the backup file (Quick Share, email, Drive...).
Future<void> shareBackup(AppServices services) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$kBackupFileName');
  await file.writeAsString(encodeBackup(services));
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/json')],
      text: 'Decor Lens data',
    ),
  );
}

/// Lets the user choose a backup file and loads it. Returns null if they
/// cancelled.
Future<String?> pickAndRestoreBackup(AppServices services) async {
  final picked = await FilePicker.pickFile();
  if (picked == null) return null;
  final text = utf8.decode(await picked.readAsBytes());
  return restoreBackup(services, text);
}
