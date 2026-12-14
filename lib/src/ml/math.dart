import 'dart:math' as math;

/// Numerically stable softmax over an arbitrary list of logits.
List<double> softmax(List<double> logits) {
  if (logits.isEmpty) return const [];
  var maxLogit = logits.first;
  for (final value in logits) {
    if (value > maxLogit) maxLogit = value;
  }
  var sum = 0.0;
  final probs = List<double>.filled(logits.length, 0);
  for (var i = 0; i < logits.length; i++) {
    final e = math.exp(logits[i] - maxLogit);
    probs[i] = e;
    sum += e;
  }
  if (sum == 0 || !sum.isFinite) {
    return List<double>.filled(logits.length, 1 / logits.length);
  }
  for (var i = 0; i < probs.length; i++) {
    probs[i] /= sum;
  }
  return probs;
}

/// Index of the largest value in [values].
int argmax(List<double> values) {
  if (values.isEmpty) return -1;
  var best = 0;
  for (var i = 1; i < values.length; i++) {
    if (values[i] > values[best]) best = i;
  }
  return best;
}

/// Indices of the `k` highest values, highest first.
List<int> topKIndices(List<double> values, int k) {
  final indices = List<int>.generate(values.length, (i) => i);
  indices.sort((a, b) => values[b].compareTo(values[a]));
  return indices.take(math.min(k, indices.length)).toList(growable: false);
}
