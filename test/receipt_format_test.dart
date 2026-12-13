// The `Na.` reference (v5): a UUID v4, UPPERCASE hyphenated hex.
//
// Covers the shape (8-4-4-4-12, version nibble 4, variant nibble
// 8/9/A/B, all uppercase) and uniqueness across 100 generations.
import 'package:biashara_pos/core/utils/receipt_format.dart';
import 'package:flutter_test/flutter_test.dart';

/// UUID v4, UPPERCASE hyphenated hex, 36 characters.
final _naRefPattern =
    RegExp(r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$');

void main() {
  test('generateNaRef matches the UUID v4 shape', () {
    final ref = generateNaRef();
    expect(ref.length, 36);
    expect(ref, matches(_naRefPattern));
  });

  test('generateNaRef is unique across 100 generations', () {
    final refs = {for (var i = 0; i < 100; i++) generateNaRef()};
    expect(refs.length, 100);
    for (final ref in refs) {
      expect(ref, matches(_naRefPattern));
    }
  });
}
