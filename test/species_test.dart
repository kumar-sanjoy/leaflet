import 'package:flutter_test/flutter_test.dart';
import 'package:leaflet/src/core/species.dart';

void main() {
  group('prettifyKey', () {
    test('humanises snake_case labels', () {
      expect(prettifyKey('rose_periwinkle'), 'Rose Periwinkle');
      expect(prettifyKey('wood_apple'), 'Wood Apple');
      expect(prettifyKey('mango'), 'Mango');
    });
  });

  group('speciesFromKey', () {
    test('keeps the model index and adds a Bangla name', () {
      final mango = speciesFromKey(6, 'mango');
      expect(mango.id, 6);
      expect(mango.englishName, 'Mango');
      expect(mango.localName, 'আম');
    });

    test('falls back gracefully when no translation exists', () {
      final unknown = speciesFromKey(0, 'bitter_vine');
      expect(unknown.englishName, 'Bitter Vine');
      expect(unknown.localName, isNull);
    });
  });
}
