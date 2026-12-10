import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// The switches in the scan screen's menu, remembered between launches.
class SettingsStore extends ChangeNotifier {
  File? _file;

  /// Floating labels, snow, the eco bubble and the other effects.
  bool arEffects = true;

  /// Use the motion sensor to keep effects attached to the object.
  bool steady = true;

  Future<void> load() async {
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/settings.json');
    if (await _file!.exists()) {
      try {
        final json =
            jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        arEffects = (json['arEffects'] ?? true) as bool;
        steady = (json['steady'] ?? true) as bool;
      } catch (e) {
        debugPrint('Could not read settings: $e');
      }
    }
    notifyListeners();
  }

  Future<void> update({bool? arEffects, bool? steady}) async {
    this.arEffects = arEffects ?? this.arEffects;
    this.steady = steady ?? this.steady;
    notifyListeners();
    await _file?.writeAsString(
      jsonEncode({'arEffects': this.arEffects, 'steady': this.steady}),
    );
  }
}
