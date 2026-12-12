import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../config.dart';
import 'matcher.dart';

/// Turns an image into a 1024-number "fingerprint" with MobileNet V3.
/// Two pictures of the same decoration give similar fingerprints.
class Embedder {
  Embedder._(this._interpreter);

  final Interpreter _interpreter;

  static Future<Embedder> load() async {
    final options = InterpreterOptions()..threads = 2;
    final interpreter = await Interpreter.fromAsset(
      'assets/models/mobilenet_v3_small.tflite',
      options: options,
    );
    return Embedder._(interpreter);
  }

  /// [input] is size x size x 3 RGB values in the range 0 to 1.
  Float32List embed(Float32List input) {
    _interpreter.getInputTensor(0).data = input.buffer.asUint8List(
      input.offsetInBytes,
      input.lengthInBytes,
    );
    _interpreter.invoke();
    final bytes = Uint8List.fromList(_interpreter.getOutputTensor(0).data);
    return l2Normalize(bytes.buffer.asFloat32List());
  }

  /// Embeds an encoded photo (JPEG or PNG). Returns null if it can't be read.
  Float32List? embedEncodedImage(Uint8List encoded) {
    final decoded = img.decodeImage(encoded);
    if (decoded == null) return null;
    return embed(imageToModelInput(decoded));
  }

  void close() => _interpreter.close();
}

/// Centre-crops and scales a decoded photo into the model input.
Float32List imageToModelInput(img.Image source, {int size = kModelInputSize}) {
  final square = img.copyResizeCropSquare(
    img.bakeOrientation(source),
    size: size,
  );
  final out = Float32List(size * size * 3);
  var o = 0;
  for (final pixel in square) {
    out[o++] = pixel.rNormalized.toDouble();
    out[o++] = pixel.gNormalized.toDouble();
    out[o++] = pixel.bNormalized.toDouble();
  }
  return out;
}
