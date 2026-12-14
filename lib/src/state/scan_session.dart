import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import '../core/model_spec.dart';
import '../core/species.dart';
import '../ml/leaf_classifier.dart';
import '../ml/math.dart';
import '../ml/preprocess.dart';
import 'app_settings.dart';

enum ScanStatus { starting, ready, unsupported, failed }

/// A snapshot of what the scanner currently believes, safe to render.
@immutable
class ScanSnapshot {
  const ScanSnapshot({
    this.top = const [],
    this.locked,
    this.hasSamples = false,
  });

  /// Smoothed top-K predictions, best first.
  final List<Prediction> top;

  /// Species held once it was confidently seen for several frames in a row.
  final Prediction? locked;

  /// Whether at least one frame has been classified yet.
  final bool hasSamples;

  bool get isConfident => locked != null;

  Prediction? get best => top.isEmpty ? null : top.first;
}

/// Owns the camera, the frame stream and the smoothing/lock state machine.
///
/// The screen only has to observe this notifier, which keeps the Flutter
/// widget tree free of inference bookkeeping.
class ScanSession extends ChangeNotifier {
  ScanSession({
    required this.classifier,
    required this.settings,
    this.onMatch,
  });

  final LeafClassifier classifier;
  final AppSettings settings;

  /// Called when a new species becomes the locked match.
  final void Function(Species species)? onMatch;

  ScanStatus _status = ScanStatus.starting;
  String? _errorTitle;
  String? _errorDetail;
  bool _permissionDenied = false;
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  bool _torchOn = false;
  bool _torchSupported = false;
  bool _suspended = false;
  bool _disposed = false;
  bool _processing = false;
  bool _portrait = true;
  bool _streamStarted = false;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);

  List<double>? _smoothed;
  int? _candidateId;
  int _streak = 0;
  int? _lockedId;
  ScanSnapshot _snapshot = const ScanSnapshot();

  ScanStatus get status => _status;
  String? get errorTitle => _errorTitle;
  String? get errorDetail => _errorDetail;
  bool get permissionDenied => _permissionDenied;
  CameraController? get controller => _controller;
  bool get torchOn => _torchOn;
  bool get torchSupported => _torchSupported;
  bool get isFrontCamera =>
      _controller?.description.lensDirection == CameraLensDirection.front;
  int get cameraCount => _cameras.length;
  ScanSnapshot get snapshot => _snapshot;

  /// Effective frame rotation for the current platform/orientation.
  int get quarterTurns {
    final override = settings.quarterTurnsOverride;
    if (override != null) return override;
    if (kIsWeb) return 0;
    // Android hands over the raw landscape sensor buffer; the preview widget
    // rotates it, the frame stream does not.
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _portrait ? 1 : 0;
    }
    return 0;
  }

  void setPortrait(bool portrait) {
    if (_portrait == portrait) return;
    _portrait = portrait;
  }

  Future<void> start() async {
    if (_disposed) return;
    await _openCamera(preferredIndex: _cameraIndex);
  }

  Future<void> restart() async {
    _status = ScanStatus.starting;
    _errorTitle = null;
    _errorDetail = null;
    _permissionDenied = false;
    notifyListeners();
    await _openCamera(preferredIndex: _cameraIndex);
  }

  Future<void> _openCamera({required int preferredIndex}) async {
    await _teardownCamera();
    _status = ScanStatus.starting;
    _snapshot = const ScanSnapshot();
    _smoothed = null;
    _candidateId = null;
    _streak = 0;
    _lockedId = null;
    notifyListeners();

    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras().timeout(
          const Duration(seconds: 10),
        );
      }
      if (_cameras.isEmpty) {
        _fail(
          'No camera available',
          kIsWeb
              ? 'Your browser did not expose a camera. Allow camera access '
                    'for this site, then tap Try again — or identify a leaf '
                    'from a photo.'
              : 'This device did not report a usable camera to the app. You '
                    'can still identify a leaf from a photo.',
        );
        return;
      }
      final index = _resolveIndex(preferredIndex);
      final camera = _cameras[index];
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: _formatForPlatform(),
      );
      // A pending permission prompt can leave this hanging forever; give the
      // user a way out instead of an endless "Starting camera" screen.
      await controller.initialize().timeout(const Duration(seconds: 25));
      if (_disposed) {
        await controller.dispose();
        return;
      }
      _cameraIndex = index;
      _controller = controller;
      _torchSupported =
          !kIsWeb && camera.lensDirection == CameraLensDirection.back;
      _torchOn = false;
      final streaming = await _startStream();
      if (_disposed) return;
      if (!streaming) {
        await controller.dispose();
        _controller = null;
        return;
      }
      _status = ScanStatus.ready;
      _errorTitle = null;
      _errorDetail = null;
      _permissionDenied = false;
      notifyListeners();
    } on CameraException catch (error) {
      _handleCameraException(error);
    } on TimeoutException {
      _fail(
        'The camera is taking too long',
        'No frames arrived. Check that Leaflet is allowed to use the camera, '
            'then tap Try again — or identify a leaf from a photo.',
      );
    } catch (error) {
      _fail('Camera unavailable', '$error');
    }
  }

  ImageFormatGroup _formatForPlatform() {
    if (kIsWeb) return ImageFormatGroup.unknown;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return ImageFormatGroup.yuv420;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return ImageFormatGroup.bgra8888;
    }
    return ImageFormatGroup.unknown;
  }

  int _resolveIndex(int preferred) {
    if (preferred > 0 && preferred < _cameras.length) return preferred;
    // Start on the rear camera when one exists, but honour an explicit switch
    // to the selfie camera.
    final back = _cameras.indexWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
    );
    return back >= 0 ? back : 0;
  }

  Future<bool> _startStream() async {
    final controller = _controller;
    if (controller == null) return false;
    if (_streamStarted) return true;
    try {
      await controller.startImageStream(_onFrame);
      _streamStarted = true;
      return true;
    } on CameraException catch (error) {
      _fail(
        'Live scanning is not available',
        'This camera cannot stream frames to the app '
            '(${error.code}). Identify a leaf from a photo instead.',
      );
      return false;
    } catch (error) {
      _fail(
        'Live scanning is not available',
        'The camera stream could not be started ($error). Identify a leaf '
            'from a photo instead.',
      );
      return false;
    }
  }

  Future<void> switchCamera() async {
    if (_cameras.length < 2) return;
    final next = (_cameraIndex + 1) % _cameras.length;
    _cameraIndex = next;
    _status = ScanStatus.starting;
    notifyListeners();
    await _openCamera(preferredIndex: next);
  }

  Future<bool> toggleTorch() async {
    final controller = _controller;
    if (controller == null) return false;
    try {
      _torchOn = !_torchOn;
      await controller.setFlashMode(_torchOn ? FlashMode.torch : FlashMode.off);
      notifyListeners();
      return true;
    } catch (_) {
      _torchOn = false;
      _torchSupported = false;
      notifyListeners();
      return false;
    }
  }

  void _onFrame(CameraImage image) {
    if (_disposed || _suspended) return;
    final now = DateTime.now();
    if (_processing ||
        now.difference(_lastRun) < ModelSpec.inferenceInterval) {
      return;
    }
    _processing = true;
    _lastRun = now;
    unawaited(_process(image));
  }

  Future<void> _process(CameraImage image) async {
    try {
      // Sampling is synchronous, so the frame buffer is still valid here.
      final tensor = tensorFromCameraImage(image, quarterTurns: quarterTurns);
      final result = await classifier.classify(tensor);
      if (_disposed || _suspended) return;
      _ingest(result);
    } catch (_) {
      // A single bad frame should not break the live view; the next frame
      // runs the same pipeline again.
    } finally {
      _processing = false;
    }
  }

  void _ingest(Classification result) {
    final probabilities = result.probabilities;
    final previous = _smoothed;
    final smoothed = List<double>.filled(probabilities.length, 0);
    if (previous == null || previous.length != probabilities.length) {
      smoothed.setAll(0, probabilities);
    } else {
      for (var i = 0; i < probabilities.length; i++) {
        smoothed[i] = 0.6 * probabilities[i] + 0.4 * previous[i];
      }
    }
    _smoothed = smoothed;

    final bestIndex = argmax(smoothed);
    final bestScore = smoothed[bestIndex];
    final threshold = settings.threshold;

    if (bestScore >= threshold) {
      if (_candidateId == bestIndex) {
        _streak++;
      } else {
        _candidateId = bestIndex;
        _streak = 1;
      }
      if (_streak >= ModelSpec.lockStreak) {
        final isNewMatch = _lockedId != bestIndex;
        _lockedId = bestIndex;
        if (isNewMatch) {
          onMatch?.call(classifier.catalog.byId(bestIndex));
        }
      }
    } else {
      _candidateId = null;
      _streak = 0;
      if (_lockedId != null && bestScore < threshold - 0.12) {
        _lockedId = null;
      }
    }

    final catalog = classifier.catalog;
    final top = <Prediction>[
      for (final index in topKIndices(smoothed, ModelSpec.topK))
        if (index < catalog.length)
          Prediction(species: catalog.byId(index), score: smoothed[index]),
    ];

    final lockedId = _lockedId;
    _snapshot = ScanSnapshot(
      top: top,
      locked: lockedId == null
          ? null
          : Prediction(
              species: catalog.byId(lockedId),
              score: smoothed[lockedId],
            ),
      hasSamples: true,
    );
    notifyListeners();
  }

  void _handleCameraException(CameraException error) {
    final code = error.code.toLowerCase();
    final denied =
        code.contains('denied') ||
        code.contains('notallowed') ||
        code.contains('security') ||
        code.contains('restricted') ||
        code.contains('permission');
    if (denied) {
      _permissionDenied = true;
      _fail(
        'Camera access is off',
        kIsWeb
            ? 'Allow camera access for this site in your browser, reload the '
                  'page and try again — or identify a leaf from a photo.'
            : 'Allow camera access for Leaflet in your system settings, then '
                  'try again — or identify a leaf from a photo instead.',
      );
    } else if (code.contains('notfound') || code.contains('not found')) {
      _fail(
        'No camera available',
        'This device did not report a usable camera to the app.',
      );
    } else {
      _fail('Camera error', error.description ?? error.code);
    }
  }

  void _fail(String title, String detail) {
    if (_disposed) return;
    _status = ScanStatus.failed;
    _errorTitle = title;
    _errorDetail = detail;
    notifyListeners();
  }

  /// Stops streaming when the app goes to the background.
  Future<void> suspend() async {
    _suspended = true;
    final controller = _controller;
    if (controller != null && _streamStarted) {
      try {
        await controller.stopImageStream();
      } catch (_) {}
      _streamStarted = false;
    }
  }

  Future<void> resume() async {
    if (_disposed) return;
    _suspended = false;
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      await _startStream();
      if (_streamStarted) return;
    }
    await _openCamera(preferredIndex: _cameraIndex);
  }

  Future<void> _teardownCamera() async {
    final controller = _controller;
    _controller = null;
    _streamStarted = false;
    if (controller != null) {
      try {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
      } catch (_) {}
      try {
        await controller.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final controller = _controller;
    _controller = null;
    // Fire-and-forget: the widget is going away, resources are freed natively.
    unawaited(() async {
      if (controller != null) {
        try {
          await controller.dispose();
        } catch (_) {}
      }
    }());
    super.dispose();
  }
}
