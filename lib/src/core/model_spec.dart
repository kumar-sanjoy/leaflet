/// Everything the app needs to know about the exported LeafNet model.
///
/// The artifacts are produced by `train_leafnet_mac.py` and `export_onnx.py`
/// in the separate LeafNet training repository:
///   * `LeafNet_fp32.onnx`  – MobileNetV3-Large, 224x224 RGB, opset 18
///   * `LeafNet_labels.json` – index -> class name
class ModelSpec {
  const ModelSpec._();

  /// Self-contained fp32 graph copied from `LeafNet_artifacts/`.
  static const String modelAsset = 'assets/models/LeafNet.onnx';

  /// Index -> class name mapping copied from the same artifacts folder.
  static const String labelsAsset = 'assets/data/labels.json';

  /// Square input side expected by the graph, in pixels.
  static const int inputSize = 224;

  /// ImageNet statistics used both in training and evaluation.
  static const List<double> mean = [0.485, 0.456, 0.406];
  static const List<double> std = [0.229, 0.224, 0.225];

  /// Fraction of the shortest frame side kept by the centre crop.
  ///
  /// Training used `Resize(256)` + `CenterCrop(224)`, i.e. 224/256 = 0.875.
  static const double cropFactor = 0.875;

  /// Below this softmax score the app says "not sure" instead of guessing.
  static const double defaultThreshold = 0.60;

  /// How often a camera frame is pushed through the network while scanning.
  static const Duration inferenceInterval = Duration(milliseconds: 700);

  /// Consecutive confident frames required before a match is announced.
  static const int lockStreak = 3;

  /// Number of alternative matches shown under the main prediction.
  static const int topK = 3;
}
