import 'dart:convert';
import 'dart:io';

import 'package:decor_lens/services/decoration_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bundled decorations.json is valid', () {
    final data = DecorationData.fromJson(
      jsonDecode(File(kSeedAsset).readAsStringSync()) as Map<String, dynamic>,
    );
    expect(data.categories, hasLength(4));
    expect(data.decorations, isNotEmpty);
    expect(
      {for (final d in data.decorations) d.id}.length,
      data.decorations.length,
    );
    for (final d in data.decorations) {
      expect(data.categories, contains(d.category));
      for (final photo in d.photos) {
        expect(
          File('assets/decorations/photos/$photo').existsSync(),
          isTrue,
          reason: photo,
        );
      }
      // Survives a save and reload.
      expect(
        jsonEncode(d.toJson()),
        jsonEncode(
          DecorationData.fromJson({
            'decorations': [d.toJson()],
          }).decorations.single.toJson(),
        ),
      );
    }
  });
}
