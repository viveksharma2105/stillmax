import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stillmax/services/icon_cache.dart';

void main() {
  group('IconCache (LRU + Byte Budget)', () {
    test('evicts least-recently-used entry instead of FIFO oldest', () {
      final cache = IconCache.withBudget(maxEntries: 2, maxBytes: 1024);
      cache.put('a', Uint8List(10));
      cache.put('b', Uint8List(10));
      // Touch 'a' so 'b' becomes LRU.
      expect(cache.get('a'), isNotNull);
      cache.put('c', Uint8List(10));

      expect(cache.get('a'), isNotNull);
      expect(cache.get('b'), isNull);
      expect(cache.get('c'), isNotNull);
    });

    test('enforces byte budget strictly', () {
      final cache = IconCache.withBudget(maxEntries: 10, maxBytes: 25);
      cache.put('a', Uint8List(10));
      cache.put('b', Uint8List(10));
      cache.put('c', Uint8List(10)); // Total would be 30 -> evicts 'a'

      expect(cache.currentBytes, 20);
      expect(cache.get('a'), isNull);
      expect(cache.get('c'), isNotNull);
    });
  });
}
