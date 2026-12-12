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

  /// Christmas music in the background.
  bool music = true;

  /// Read each decoration's eco story aloud when it is recognised.
  bool narration = true;

  /// Everything silent: no music, voice or sound effects.
  bool muted = false;

  /// Visitor mode: editing, teaching and deleting are hidden.
  bool visitor = false;

  Future<void> load() async {
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/settings.json');
    if (await _file!.exists()) {
      try {
        final json =
            jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        arEffects = (json['arEffects'] ?? true) as bool;
        steady = (json['steady'] ?? true) as bool;
        music = (json['music'] ?? true) as bool;
        narration = (json['narration'] ?? true) as bool;
        muted = (json['muted'] ?? false) as bool;
        visitor = (json['visitor'] ?? false) as bool;
      } catch (e) {
        debugPrint('Could not read settings: $e');
      }
    }
    notifyListeners();
  }

  Future<void> update({
    bool? arEffects,
    bool? steady,
    bool? music,
    bool? narration,
    bool? muted,
    bool? visitor,
  }) async {
    this.arEffects = arEffects ?? this.arEffects;
    this.steady = steady ?? this.steady;
    this.music = music ?? this.music;
    this.narration = narration ?? this.narration;
    this.muted = muted ?? this.muted;
    this.visitor = visitor ?? this.visitor;
    notifyListeners();
    await _file?.writeAsString(
      jsonEncode({
        'arEffects': this.arEffects,
        'steady': this.steady,
        'music': this.music,
        'narration': this.narration,
        'muted': this.muted,
        'visitor': this.visitor,
      }),
    );
  }
}
