import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../config.dart';

/// Scales [v] to unit length in place and returns it.
Float32List l2Normalize(Float32List v) {
  var sum = 0.0;
  for (final x in v) {
    sum += x * x;
  }
  final norm = math.sqrt(sum);
  if (norm > 0) {
    for (var i = 0; i < v.length; i++) {
      v[i] = v[i] / norm;
    }
  }
  return v;
}

/// Cosine similarity of two unit-length vectors.
double similarity(Float32List a, Float32List b) {
  var dot = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
  }
  return dot;
}

class MatchCandidate {
  const MatchCandidate(this.id, this.score, {required this.accepted});

  final String id;
  final double score;

  /// Whether the score cleared the threshold and the margin over the runner-up.
  final bool accepted;
}

/// Finds the decoration whose reference shots look most like [query].
/// Returns null when there are no references at all.
MatchCandidate? bestMatch(
  Float32List query,
  Map<String, List<Float32List>> references, {
  double threshold = kMatchThreshold,
  double margin = kMatchMargin,
}) {
  String? bestId;
  var best = -1.0;
  var second = -1.0;
  references.forEach((id, shots) {
    if (shots.isEmpty) return;
    var score = -1.0;
    for (final shot in shots) {
      score = math.max(score, similarity(query, shot));
    }
    if (score > best) {
      second = best;
      best = score;
      bestId = id;
    } else if (score > second) {
      second = score;
    }
  });
  if (bestId == null) return null;
  return MatchCandidate(
    bestId!,
    best,
    accepted: best >= threshold && best - second >= margin,
  );
}

/// Keeps the shown decoration steady across noisy frames.
class MatchSmoother {
  MatchSmoother({this.window = kSmoothingWindow, this.votes = kSmoothingVotes});

  final int window;
  final int votes;
  final Queue<String?> _recent = Queue();

  /// Feed the accepted id for a frame (or null) and get the id to show.
  String? add(String? id) {
    _recent.addLast(id);
    if (_recent.length > window) _recent.removeFirst();
    final counts = <String, int>{};
    for (final r in _recent) {
      if (r != null) counts[r] = (counts[r] ?? 0) + 1;
    }
    String? winner;
    var top = 0;
    counts.forEach((key, value) {
      if (value > top) {
        top = value;
        winner = key;
      }
    });
    return top >= votes ? winner : null;
  }

  void reset() => _recent.clear();
}
