import 'package:flutter/foundation.dart';

import '../core/model_spec.dart';

/// User-tunable scanning behaviour, shared by the live and photo screens.
class AppSettings extends ChangeNotifier {
  double _threshold = ModelSpec.defaultThreshold;
  int? _quarterTurnsOverride;
  bool _showAlternatives = true;

  /// Minimum softmax score before a species is announced.
  double get threshold => _threshold;

  /// Manual frame rotation (0-3 quarter turns clockwise). `null` means the
  /// platform default: Android portrait frames are rotated 90° because the
  /// sensor buffer is landscape, everything else is used as delivered.
  int? get quarterTurnsOverride => _quarterTurnsOverride;

  bool get showAlternatives => _showAlternatives;

  set threshold(double value) {
    final clamped = value.clamp(0.30, 0.95);
    if (clamped == _threshold) return;
    _threshold = clamped;
    notifyListeners();
  }

  set quarterTurnsOverride(int? value) {
    if (value == _quarterTurnsOverride) return;
    _quarterTurnsOverride = value;
    notifyListeners();
  }

  set showAlternatives(bool value) {
    if (value == _showAlternatives) return;
    _showAlternatives = value;
    notifyListeners();
  }

  void reset() {
    _threshold = ModelSpec.defaultThreshold;
    _quarterTurnsOverride = null;
    _showAlternatives = true;
    notifyListeners();
  }
}
