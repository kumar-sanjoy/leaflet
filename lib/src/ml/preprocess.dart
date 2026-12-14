import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;

import '../core/model_spec.dart';

/// Converts camera frames and still images into the NCHW `float32` tensor the
/// LeafNet graph expects: 1x3x224x224, ImageNet-normalised, centre cropped.
///
/// The sampler walks the 224x224 output grid once and reads a single source
/// pixel per output pixel (nearest neighbour). That is deliberately cheap so
/// frames can be classified live on a phone without a full-frame copy.

/// Samples a region from an arbitrary pixel source.
///
/// [rgbAt] must return `0xRRGGBB` for the given source coordinate. Set
/// [quarterTurns] to rotate the source clockwise before cropping; Android
/// delivers landscape sensor buffers even when the phone is held upright, so
/// the live scanner passes `1` there.
Float32List sampleTensor({
  required int srcWidth,
  required int srcHeight,
  required int Function(int x, int y) rgbAt,
  int size = ModelSpec.inputSize,
  double cropFactor = ModelSpec.cropFactor,
  int quarterTurns = 0,
}) {
  final turns = quarterTurns % 4;
  final rotatedWidth = turns.isOdd ? srcHeight : srcWidth;
  final rotatedHeight = turns.isOdd ? srcWidth : srcHeight;

  final side = cropFactor * math.min(rotatedWidth, rotatedHeight);
  final step = side / size;
  final offsetX = (rotatedWidth - side) / 2.0;
  final offsetY = (rotatedHeight - side) / 2.0;

  final planeSize = size * size;
  final tensor = Float32List(planeSize * 3);
  final invStdR = 1 / (255.0 * ModelSpec.std[0]);
  final invStdG = 1 / (255.0 * ModelSpec.std[1]);
  final invStdB = 1 / (255.0 * ModelSpec.std[2]);

  for (var y = 0; y < size; y++) {
    final v = offsetY + (y + 0.5) * step;
    for (var x = 0; x < size; x++) {
      final u = offsetX + (x + 0.5) * step;

      int sx;
      int sy;
      switch (turns) {
        case 1: // 90° clockwise
          sx = v.toInt();
          sy = (srcHeight - 1 - u).toInt();
        case 2: // 180°
          sx = (srcWidth - 1 - u).toInt();
          sy = (srcHeight - 1 - v).toInt();
        case 3: // 90° counter-clockwise
          sx = (srcWidth - 1 - v).toInt();
          sy = u.toInt();
        default:
          sx = u.toInt();
          sy = v.toInt();
      }
      sx = sx.clamp(0, srcWidth - 1);
      sy = sy.clamp(0, srcHeight - 1);

      final rgb = rgbAt(sx, sy);
      final index = y * size + x;
      tensor[index] =
          ((rgb >> 16) & 0xFF) * invStdR - ModelSpec.mean[0] / ModelSpec.std[0];
      tensor[planeSize + index] =
          ((rgb >> 8) & 0xFF) * invStdG - ModelSpec.mean[1] / ModelSpec.std[1];
      tensor[planeSize * 2 + index] =
          (rgb & 0xFF) * invStdB - ModelSpec.mean[2] / ModelSpec.std[2];
    }
  }
  return tensor;
}

/// Tensor from a packed RGBA buffer (4 bytes per pixel, as delivered by the
/// web camera implementation).
Float32List tensorFromRgbaPixels(
  Uint8List rgba,
  int width,
  int height, {
  int quarterTurns = 0,
  int size = ModelSpec.inputSize,
  double cropFactor = ModelSpec.cropFactor,
}) => sampleTensor(
  srcWidth: width,
  srcHeight: height,
  quarterTurns: quarterTurns,
  size: size,
  cropFactor: cropFactor,
  rgbAt: (x, y) {
    final i = (y * width + x) * 4;
    return (rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2];
  },
);

/// Tensor from any frame the `camera` plugin hands to `onLatestImageAvailable`.
Float32List tensorFromCameraImage(
  CameraImage image, {
  int quarterTurns = 0,
  int size = ModelSpec.inputSize,
  double cropFactor = ModelSpec.cropFactor,
}) {
  final group = image.format.group;
  final raw = image.format.raw;

  if (group == ImageFormatGroup.yuv420 && image.planes.length >= 3) {
    return _fromYuv420(image, quarterTurns, size, cropFactor);
  }
  if (group == ImageFormatGroup.nv21 && image.planes.isNotEmpty) {
    return _fromNv21(image, quarterTurns, size, cropFactor);
  }
  if (group == ImageFormatGroup.bgra8888 && image.planes.isNotEmpty) {
    final plane = image.planes.first;
    return sampleTensor(
      srcWidth: image.width,
      srcHeight: image.height,
      quarterTurns: quarterTurns,
      size: size,
      cropFactor: cropFactor,
      rgbAt: (x, y) {
        final i = y * plane.bytesPerRow + x * 4;
        return (plane.bytes[i + 2] << 16) |
            (plane.bytes[i + 1] << 8) |
            plane.bytes[i];
      },
    );
  }
  // camera_web hands back RGBA bytes tagged as unknown/'rgba8888'.
  if ((raw == 'rgba8888' || group == ImageFormatGroup.unknown) &&
      image.planes.isNotEmpty &&
      (image.planes.first.bytesPerPixel ?? 0) >= 4) {
    final plane = image.planes.first;
    return sampleTensor(
      srcWidth: image.width,
      srcHeight: image.height,
      quarterTurns: quarterTurns,
      size: size,
      cropFactor: cropFactor,
      rgbAt: (x, y) {
        final i = y * plane.bytesPerRow + x * 4;
        return (plane.bytes[i] << 16) |
            (plane.bytes[i + 1] << 8) |
            plane.bytes[i + 2];
      },
    );
  }
  if (group == ImageFormatGroup.jpeg && image.planes.isNotEmpty) {
    return tensorFromEncodedImage(
      image.planes.first.bytes,
      quarterTurns: quarterTurns,
      size: size,
      cropFactor: cropFactor,
    );
  }
  throw UnsupportedError(
    'Unsupported camera frame format: group=$group, raw=$raw',
  );
}

/// Tensor from a JPEG/PNG/HEIC still image, honouring its EXIF orientation.
Float32List tensorFromEncodedImage(
  Uint8List bytes, {
  int quarterTurns = 0,
  int size = ModelSpec.inputSize,
  double cropFactor = ModelSpec.cropFactor,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Could not decode the selected image.');
  }
  final source = img.bakeOrientation(decoded);
  return sampleTensor(
    srcWidth: source.width,
    srcHeight: source.height,
    quarterTurns: quarterTurns,
    size: size,
    cropFactor: cropFactor,
    rgbAt: (x, y) {
      final pixel = source.getPixel(x, y);
      return (pixel.r.toInt() << 16) |
          (pixel.g.toInt() << 8) |
          pixel.b.toInt();
    },
  );
}

Float32List _fromYuv420(
  CameraImage image,
  int quarterTurns,
  int size,
  double cropFactor,
) {
  final yPlane = image.planes[0];
  final uPlane = image.planes[1];
  final vPlane = image.planes[2];
  final yBuffer = yPlane.bytes;
  final uBuffer = uPlane.bytes;
  final vBuffer = vPlane.bytes;
  final yRowStride = yPlane.bytesPerRow;
  final uvRowStride = uPlane.bytesPerRow;
  final uvPixelStride = uPlane.bytesPerPixel ?? 1;

  return sampleTensor(
    srcWidth: image.width,
    srcHeight: image.height,
    quarterTurns: quarterTurns,
    size: size,
    cropFactor: cropFactor,
    rgbAt: (x, y) {
      final yIndex = y * yRowStride + x;
      final uvIndex =
          (y >> 1) * uvRowStride + (x >> 1) * uvPixelStride;
      final luma = yIndex < yBuffer.length ? yBuffer[yIndex] : 0;
      final u = uvIndex < uBuffer.length ? uBuffer[uvIndex] : 128;
      final v = uvIndex < vBuffer.length ? vBuffer[uvIndex] : 128;
      return _yuvToRgb(luma, u, v);
    },
  );
}

Float32List _fromNv21(
  CameraImage image,
  int quarterTurns,
  int size,
  double cropFactor,
) {
  final plane = image.planes.first;
  final bytes = plane.bytes;
  final rowStride = plane.bytesPerRow;
  final chromaRowStride = rowStride;
  final chromaOffset = rowStride * image.height;

  return sampleTensor(
    srcWidth: image.width,
    srcHeight: image.height,
    quarterTurns: quarterTurns,
    size: size,
    cropFactor: cropFactor,
    rgbAt: (x, y) {
      final yIndex = y * rowStride + x;
      final uvIndex =
          chromaOffset + (y >> 1) * chromaRowStride + (x >> 1) * 2;
      final luma = yIndex < bytes.length ? bytes[yIndex] : 0;
      final v = uvIndex < bytes.length ? bytes[uvIndex] : 128;
      final u =
          uvIndex + 1 < bytes.length ? bytes[uvIndex + 1] : 128;
      return _yuvToRgb(luma, u, v);
    },
  );
}

/// BT.601 limited-range YUV -> RGB, packed as 0xRRGGBB.
int _yuvToRgb(int y, int u, int v) {
  final c = y - 16;
  final d = u - 128;
  final e = v - 128;
  final r = (298 * c + 409 * e + 128) >> 8;
  final g = (298 * c - 100 * d - 208 * e + 128) >> 8;
  final b = (298 * c + 516 * d + 128) >> 8;
  return (_clamp8(r) << 16) | (_clamp8(g) << 8) | _clamp8(b);
}

int _clamp8(int value) => value < 0 ? 0 : (value > 255 ? 255 : value);
