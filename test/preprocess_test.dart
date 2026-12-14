import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:leaflet/src/ml/preprocess.dart';

void main() {
  // Mirrors the constants baked into ModelSpec.
  const rMean = 0.485, gMean = 0.456, bMean = 0.406;
  const rStd = 0.229, gStd = 0.224, bStd = 0.225;

  group('sampleTensor', () {
    test('writes NCHW channels with ImageNet normalisation', () {
      // 2x2 image: red, green / blue, white.
      final rgba = Uint8List.fromList([
        255, 0, 0, 255, //
        0, 255, 0, 255, //
        0, 0, 255, 255, //
        255, 255, 255, 255,
      ]);

      final tensor = tensorFromRgbaPixels(
        rgba,
        2,
        2,
        size: 1,
        cropFactor: 1.0,
      );

      expect(tensor.length, 3);
      // With a 1px output the sample lands on the centre of the 2x2 image,
      // i.e. the bottom-right white pixel.
      expect(tensor[0], closeTo((1.0 - rMean) / rStd, 1e-5));
      expect(tensor[1], closeTo((1.0 - gMean) / gStd, 1e-5));
      expect(tensor[2], closeTo((1.0 - bMean) / bStd, 1e-5));
    });

    test('crops to the centre of a wide frame', () {
      // 4x1 strip: red, green, blue, white. A full-height centre crop of a
      // wide frame is 1px wide, and should land on the second pixel.
      final rgba = Uint8List.fromList([
        255, 0, 0, 255, //
        0, 255, 0, 255, //
        0, 0, 255, 255, //
        255, 255, 255, 255,
      ]);

      final tensor = tensorFromRgbaPixels(
        rgba,
        4,
        1,
        size: 1,
        cropFactor: 1.0,
      );
      // Centre of a 4x1 source is x = 2 -> blue.
      expect(tensor[2], closeTo((1.0 - bMean) / bStd, 1e-5));
    });

    test('applies clockwise quarter turns', () {
      final rgba = Uint8List.fromList([
        255, 0, 0, 255, // (0,0) red
        0, 255, 0, 255, // (1,0) green
        0, 0, 255, 255, // (0,1) blue
        255, 255, 255, 255, // (1,1) white
      ]);

      Float32List sample(int turns) => tensorFromRgbaPixels(
        rgba,
        2,
        2,
        size: 1,
        cropFactor: 1.0,
        quarterTurns: turns,
      );

      final upright = sample(0);
      final quarter = sample(1);
      final half = sample(2);

      // turns=0 samples white, turns=1 green, turns=2 red at the centre.
      expect(upright[0], closeTo((1.0 - rMean) / rStd, 1e-5));
      expect(quarter[1], closeTo((1.0 - gMean) / gStd, 1e-5));
      expect(half[0], closeTo((1.0 - rMean) / rStd, 1e-5));
      expect(half[1], closeTo((0.0 - gMean) / gStd, 1e-5));
    });

    test('produces a full 1x3x224x224 tensor by default', () {
      final rgba = Uint8List(224 * 224 * 4);
      final tensor = tensorFromRgbaPixels(rgba, 224, 224);
      expect(tensor.length, 3 * 224 * 224);
    });
  });

  group('tensorFromEncodedImage', () {
    test('decodes a PNG and normalises it', () {
      final source = img.fill(
        img.Image(width: 8, height: 8),
        color: img.ColorRgb8(0, 255, 0),
      );
      final bytes = Uint8List.fromList(img.encodePng(source));

      final tensor = tensorFromEncodedImage(bytes, size: 2, cropFactor: 1.0);

      expect(tensor.length, 12);
      for (var i = 0; i < 4; i++) {
        expect(tensor[i], closeTo((0.0 - rMean) / rStd, 1e-4));
        expect(tensor[4 + i], closeTo((1.0 - gMean) / gStd, 1e-4));
        expect(tensor[8 + i], closeTo((0.0 - bMean) / bStd, 1e-4));
      }
    });

    test('throws for bytes that are not an image', () {
      expect(
        () => tensorFromEncodedImage(Uint8List.fromList([1, 2, 3, 4])),
        throwsFormatException,
      );
    });
  });
}
