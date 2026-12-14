import 'package:flutter/foundation.dart';

/// Live camera streaming is provided by the `camera` plugin on Android, iOS
/// and the web. Desktop builds fall back to identifying photos.
bool get supportsLiveCamera {
  if (kIsWeb) return true;
  return defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
}

/// Human readable platform hint for screens that cannot stream.
String get unsupportedCameraHint => kIsWeb
    ? 'Your browser could not start a camera stream.'
    : 'Live camera scanning is available on Android, iOS and the web. '
          'On desktop you can identify a leaf from a photo.';
