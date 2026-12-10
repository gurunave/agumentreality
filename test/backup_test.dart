import 'dart:convert';
import 'dart:typed_data';

import 'package:decor_lens/services/reference_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('taught shots survive export and import', () async {
    final a = ReferenceStore();
    await a.addTaught('x', Float32List.fromList([0.25, -1.5, 3]));
    await a.addTaught('x', Float32List.fromList([1, 2, 3]));
    final text = jsonEncode(a.exportJson());

    final b = ReferenceStore();
    await b.addTaught('x', Float32List.fromList([9, 9, 9]));
    await b.addTaught('y', Float32List.fromList([7, 7, 7]));
    await b.importJson(jsonDecode(text) as Map<String, dynamic>);

    expect(b.taughtCount('x'), 2);
    expect(b.all['x']![0], [0.25, -1.5, 3]);
    expect(b.taughtCount('y'), 1, reason: 'other decorations are kept');
  });
}
