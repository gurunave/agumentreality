import 'dart:typed_data';

import 'package:decor_lens/services/matcher.dart';
import 'package:flutter_test/flutter_test.dart';

Float32List vec(List<double> v) => l2Normalize(Float32List.fromList(v));

void main() {
  final refs = {
    'tree': [
      vec([1, 0, 0]),
      vec([0.9, 0.1, 0]),
    ],
    'snowman': [
      vec([0, 1, 0]),
    ],
    'empty': <Float32List>[],
  };

  test('picks the closest decoration', () {
    final m = bestMatch(vec([0.95, 0.05, 0]), refs)!;
    expect(m.id, 'tree');
    expect(m.accepted, isTrue);
  });

  test('rejects a weak match', () {
    final m = bestMatch(vec([0.3, 0.3, 0.9]), refs)!;
    expect(m.accepted, isFalse);
  });

  test('rejects when two decorations are too close to call', () {
    final m = bestMatch(vec([1, 1, 0]), {
      'tree': [
        vec([1, 0, 0]),
      ],
      'snowman': [
        vec([0, 1, 0]),
      ],
    })!;
    expect(m.score, greaterThan(0.7));
    expect(m.accepted, isFalse);
  });

  test('returns null without references', () {
    expect(bestMatch(vec([1, 0, 0]), {}), isNull);
  });

  test('smoother needs several agreeing frames and then lets go', () {
    final s = MatchSmoother(window: 5, votes: 3);
    expect(s.add('tree'), isNull);
    expect(s.add('tree'), isNull);
    expect(s.add('tree'), 'tree');
    expect(s.add(null), 'tree');
    expect(s.add(null), 'tree');
    expect(s.add(null), isNull);
  });
}
