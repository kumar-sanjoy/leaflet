import 'package:flutter_test/flutter_test.dart';
import 'package:leaflet/src/ml/math.dart';

void main() {
  group('softmax', () {
    test('produces a probability distribution', () {
      final probs = softmax([1.0, 2.0, 3.0]);
      expect(probs.length, 3);
      expect(probs.reduce((a, b) => a + b), closeTo(1.0, 1e-9));
      expect(probs[2], greaterThan(probs[1]));
      expect(probs[1], greaterThan(probs[0]));
    });

    test('is numerically stable for large logits', () {
      final probs = softmax([1000.0, 1001.0, 999.0]);
      expect(probs.every((p) => p >= 0 && p <= 1), isTrue);
      expect(probs.reduce((a, b) => a + b), closeTo(1.0, 1e-9));
    });

    test('handles an empty logit vector', () {
      expect(softmax(const []), isEmpty);
    });
  });

  group('argmax', () {
    test('returns the index of the highest score', () {
      expect(argmax([0.1, 0.7, 0.2]), 1);
      expect(argmax([0.9, 0.1]), 0);
      expect(argmax(const []), -1);
    });
  });

  group('topKIndices', () {
    test('ranks scores from highest to lowest', () {
      final probs = [0.1, 0.5, 0.2, 0.15, 0.05];
      expect(topKIndices(probs, 3), [1, 2, 3]);
    });

    test('never returns more entries than available', () {
      expect(topKIndices([0.3, 0.7], 5), hasLength(2));
    });
  });
}
