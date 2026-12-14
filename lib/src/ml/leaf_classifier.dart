import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../core/model_spec.dart';
import '../core/species.dart';
import 'math.dart';

/// Index -> species lookup built from the exported `LeafNet_labels.json`.
class SpeciesCatalog {
  const SpeciesCatalog(this.species);

  final List<Species> species;

  int get length => species.length;

  Species byId(int id) => species[id];

  static Future<SpeciesCatalog> load({
    AssetBundle? bundle,
    String asset = ModelSpec.labelsAsset,
  }) async {
    final raw = await (bundle ?? rootBundle).loadString(asset);
    final decoded = json.decode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('labels.json must be a JSON object.');
    }
    final entries = decoded.entries
        .map((entry) => (int.parse(entry.key), entry.value as String))
        .toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    return SpeciesCatalog(
      List.unmodifiable([
        for (final (id, key) in entries) speciesFromKey(id, key),
      ]),
    );
  }
}

/// A single class hypothesis returned by the network.
class Prediction {
  const Prediction({required this.species, required this.score});

  final Species species;

  /// Softmax probability in 0..1.
  final double score;
}

/// Full result of one inference pass.
class Classification {
  const Classification({required this.probabilities, required this.top});

  final List<double> probabilities;

  /// Highest scoring species first, at most [ModelSpec.topK] entries.
  final List<Prediction> top;

  Prediction? get best => top.isEmpty ? null : top.first;
}

/// Thin wrapper around the ONNX Runtime session.
class LeafClassifier {
  LeafClassifier({OnnxRuntime? runtime}) : _runtime = runtime ?? OnnxRuntime();

  final OnnxRuntime _runtime;
  OrtSession? _session;
  String _inputName = 'input';
  SpeciesCatalog? _catalog;

  bool get isLoaded => _session != null;

  SpeciesCatalog get catalog {
    final catalog = _catalog;
    if (catalog == null) {
      throw StateError('LeafClassifier.load() must complete before use.');
    }
    return catalog;
  }

  Future<void> load() async {
    if (_session != null) return;
    _catalog = await SpeciesCatalog.load();
    final options = OrtSessionOptions(
      intraOpNumThreads: 2,
      interOpNumThreads: 1,
    );
    final session = await _createSession(options);
    _inputName = session.inputNames.isEmpty ? 'input' : session.inputNames.first;
    _session = session;
  }

  /// Native platforms copy the bundled asset to a temp file; the web build
  /// has to hand ONNX Runtime a URL, and Flutter serves bundled assets under
  /// a top-level `assets/` directory.
  Future<OrtSession> _createSession(OrtSessionOptions options) async {
    if (kIsWeb) {
      try {
        return await _runtime.createSession(
          'assets/${ModelSpec.modelAsset}',
          options: options,
        );
      } catch (_) {
        return _runtime.createSession(ModelSpec.modelAsset, options: options);
      }
    }
    return _runtime.createSessionFromAsset(
      ModelSpec.modelAsset,
      options: options,
    );
  }

  /// Runs the model on a normalised NCHW tensor and returns softmax scores.
  Future<Classification> classify(Float32List tensor) async {
    final session = _session;
    if (session == null) {
      throw StateError('LeafClassifier.load() must complete before use.');
    }
    // The graph is fixed at 1x3x224x224; declare the batch dimension here so a
    // flattened buffer can be passed in without reshaping on the Dart side.
    final input = await OrtValue.fromList(tensor, [
      1,
      3,
      ModelSpec.inputSize,
      ModelSpec.inputSize,
    ]);
    try {
      final outputs = await session.run({_inputName: input});
      if (outputs.isEmpty) {
        throw StateError('The model returned no outputs.');
      }
      try {
        final flattened = await outputs.values.first.asFlattenedList();
        final logits = [
          for (final value in flattened) (value as num).toDouble(),
        ];
        final probabilities = softmax(logits);
        return Classification(
          probabilities: probabilities,
          top: _rank(probabilities),
        );
      } finally {
        for (final tensorOut in outputs.values) {
          await tensorOut.dispose();
        }
      }
    } finally {
      await input.dispose();
    }
  }

  List<Prediction> _rank(List<double> probabilities) {
    final catalog = this.catalog;
    final count = probabilities.length < catalog.length
        ? probabilities.length
        : catalog.length;
    final indices = topKIndices(probabilities, ModelSpec.topK);
    return [
      for (final index in indices)
        if (index < count)
          Prediction(
            species: catalog.byId(index),
            score: probabilities[index],
          ),
    ];
  }

  Future<void> dispose() async {
    final session = _session;
    _session = null;
    if (session != null) await session.close();
  }
}
