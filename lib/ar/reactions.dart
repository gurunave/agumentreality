import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../models/decoration.dart';

/// What an ornament does when it is tapped.
class Reaction {
  const Reaction(this.sound, this.line, {this.pitch = 1.0});

  /// A file in assets/sounds (without .wav).
  final String sound;

  /// Shown in a speech bubble and spoken aloud.
  final String line;
  final double pitch;
}

const Map<String, (String, double, List<String>)> _lines = {
  'santa': (
    'jingle',
    0.6,
    ['Ho ho ho! Merry Christmas!', 'Ho ho ho! Have you been good this year?'],
  ),
  'reindeer': (
    'jingle',
    1.3,
    ['My nose lights the way!', 'Ready for take off!'],
  ),
  'snowman': (
    'boing',
    1.2,
    ['Brrr! I love the cold.', 'Do you want to build a snowman?'],
  ),
  'penguin': ('boing', 1.6, ['Waddle waddle!', 'Nice and chilly in here!']),
  'bell': ('bell', 1.0, ['Ding dong! Merry Christmas!']),
  'star': ('sparkle', 1.3, ['Twinkle twinkle!', 'Make a wish!']),
  'snowflake': ('sparkle', 1.4, ['No two of us are the same!']),
  'tree': ('sparkle', 1.0, ['O Christmas tree!', 'Lights on!']),
  'gift': ('pop', 1.2, ['Surprise!', 'The best gifts are reused ones.']),
  'gifts': ('pop', 1.2, ['Surprise!', 'Wrapped in old newspaper, of course.']),
  'bauble': ('bell', 1.3, ['Shiny!']),
  'candy': ('pop', 1.5, ['Sweet!']),
  'santa_hat': ('jingle', 1.0, ['Try me on!']),
  'wreath': ('sparkle', 1.0, ['Welcome!']),
  'candle': ('whoosh', 1.1, ['Stay warm!']),
  'lantern': ('whoosh', 1.0, ['Let it glow!']),
  'stocking': ('pop', 1.2, ['Fill me with treats!']),
  'gingerbread': ('boing', 1.7, ["Run, run, as fast as you can!"]),
  'holly': ('sparkle', 1.2, ['Deck the halls!']),
  'snowglobe': ('sparkle', 1.1, ['Shake me!']),
  'angel': ('sparkle', 1.5, ['Peace and joy!']),
  'sleigh': ('jingle', 0.9, ['Jingle all the way!']),
  'drum': ('drum', 1.0, ['Pa rum pum pum pum!']),
  'mitten': ('pop', 1.3, ['High five!']),
  'ice_skate': ('whoosh', 1.3, ['Wheee!']),
};

/// One eco sentence about [decoration], or null if it has nothing to say.
String? ecoFact(Decor decoration, math.Random random) {
  final facts = <String>[
    if (decoration.impactValue != null && decoration.impactLabel.isNotEmpty)
      '${decoration.name}: ${decoration.impactValue} '
          '${decoration.impactLabel}.',
    for (final m in decoration.materials)
      if (m.recycled) '${decoration.name} reuses ${m.name.toLowerCase()}.',
  ];
  return facts.isEmpty ? null : facts[random.nextInt(facts.length)];
}

/// The decoration's eco story, for reading aloud.
String narrationFor(Decor d) {
  final reused = [
    for (final m in d.materials)
      if (m.recycled) m.name.toLowerCase(),
  ];
  final parts = <String>[
    d.team.isEmpty ? '${d.name}.' : '${d.name}, by ${d.team}.',
    if (d.description.isNotEmpty) d.description,
    if (reused.length == 1) 'It gives a second life to ${reused.first}.',
    if (reused.length > 1)
      'It gives a second life to '
          '${reused.sublist(0, reused.length - 1).join(', ')} '
          'and ${reused.last}.',
    if (d.impactValue != null && d.impactLabel.isNotEmpty)
      'That is ${d.impactValue} ${d.impactLabel}.',
  ];
  return parts.join(' ');
}

Reaction reactionFor(String model, Decor? decoration, [math.Random? random]) {
  final r = random ?? math.Random();
  final (sound, pitch, lines) =
      _lines[model] ?? ('sparkle', 1.0, ['Merry Christmas!']);
  var line = lines[r.nextInt(lines.length)];
  final fact = decoration == null ? null : ecoFact(decoration, r);
  if (fact != null && r.nextInt(3) > 0) line = '$line $fact';
  return Reaction(sound, line, pitch: pitch);
}

/// Sound effects and speech. Silent where the platform has neither.
class Sfx {
  static const _channel = MethodChannel('decor_lens/sound');

  /// When true nothing makes a sound.
  static bool muted = false;

  static Future<void> play(String name) async {
    if (!muted) await _call('play', {'name': name});
  }

  static Future<void> speak(String text, {double pitch = 1.0}) async {
    if (!muted) await _call('speak', {'text': text, 'pitch': pitch});
  }

  static Future<void> stop() => _call('stop', null);

  /// Starts or pauses the background music.
  static Future<void> music(bool on) => _call('music', {'on': on && !muted});

  static Future<void> react(Reaction reaction) async {
    await play(reaction.sound);
    await speak(reaction.line, pitch: reaction.pitch);
  }

  static Future<void> _call(String method, Object? arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } catch (_) {
      // No sound on this platform; the bubble still shows.
    }
  }
}
