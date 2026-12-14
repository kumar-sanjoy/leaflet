import 'package:flutter/foundation.dart';

/// A class of plant the model can recognise.
@immutable
class Species {
  const Species({
    required this.id,
    required this.key,
    required this.englishName,
    this.localName,
  });

  /// Index of the class inside the model's logits.
  final int id;

  /// Raw class key from `LeafNet_labels.json`, e.g. `rose_periwinkle`.
  final String key;

  /// Human readable English name, e.g. "Rose Periwinkle".
  final String englishName;

  /// Optional Bangla name shown as a subtitle.
  final String? localName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Species && other.id == id && other.key == key;

  @override
  int get hashCode => Object.hash(id, key);

  @override
  String toString() => 'Species($id, $key)';
}

/// Builds a [Species] from a raw label key, adding a prettified English name
/// and a Bangla name when one is known.
Species speciesFromKey(int id, String key) => Species(
  id: id,
  key: key,
  englishName: prettifyKey(key),
  localName: _banglaNames[key],
);

/// `wood_apple` -> `Wood Apple`.
String prettifyKey(String key) => key
    .split(RegExp(r'[_\-\s]+'))
    .where((part) => part.isNotEmpty)
    .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
    .join(' ');

/// Bangla names for the 18 classes shipped with the BPLD model. Labels whose
/// translation is ambiguous are intentionally omitted rather than guessed.
const Map<String, String> _banglaNames = {
  'guava': 'পেয়ারা',
  'hibiscus': 'জবা',
  'jackfruit': 'কাঁঠাল',
  'lemon': 'লেবু',
  'lotus': 'পদ্ম',
  'mango': 'আম',
  'marigold': 'গাঁদা',
  'neem': 'নিম',
  'papaya': 'পেঁপে',
  'pathorkuchi': 'পাথরকুচি',
  'rose': 'গোলাপ',
  'rose_periwinkle': 'নয়নতারা',
  'thankuni': 'থানকুনি',
  'togor': 'টগর',
  'tulsi': 'তুলসী',
  'vasaka': 'বাসক',
  'wood_apple': 'বেল',
};
