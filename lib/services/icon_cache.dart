import 'dart:collection';
import 'dart:typed_data';

/// Byte-budgeted LRU icon cache using Dart's insertion-ordered LinkedHashMap.
class IconCache {
  static final IconCache _instance = IconCache._internal();
  factory IconCache() => _instance;
  IconCache._internal();

  /// Standalone instance for isolated unit testing.
  IconCache.withBudget({
    this.maxEntries = 180,
    this.maxBytes = 8 * 1024 * 1024,
  });

  int maxEntries = 180;
  int maxBytes = 8 * 1024 * 1024; // 8 MiB

  final LinkedHashMap<String, Uint8List> _cache = LinkedHashMap();
  int _currentBytes = 0;

  int get length => _cache.length;
  int get currentBytes => _currentBytes;

  Uint8List? get(String key) {
    final value = _cache.remove(key);
    if (value == null) return null;
    // Re-insert at the tail to mark as most-recently-used.
    _cache[key] = value;
    return value;
  }

  void put(String key, Uint8List value) {
    if (value.isEmpty) return;
    if (value.lengthInBytes > maxBytes) {
      // Single asset exceeds entire budget — skip caching.
      return;
    }

    final existing = _cache.remove(key);
    if (existing != null) {
      _currentBytes -= existing.lengthInBytes;
    }

    _cache[key] = value;
    _currentBytes += value.lengthInBytes;

    while (_cache.length > maxEntries || _currentBytes > maxBytes) {
      final oldestKey = _cache.keys.first;
      final removed = _cache.remove(oldestKey);
      if (removed != null) {
        _currentBytes -= removed.lengthInBytes;
      }
    }
  }

  void remove(String key) {
    final removed = _cache.remove(key);
    if (removed != null) {
      _currentBytes -= removed.lengthInBytes;
    }
  }

  void clear() {
    _cache.clear();
    _currentBytes = 0;
  }
}
