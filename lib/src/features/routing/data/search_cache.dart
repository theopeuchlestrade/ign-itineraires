import 'dart:collection';

class SearchCache<K, V> {
  SearchCache({required this.maxEntries, this.ttl});

  final int maxEntries;
  final Duration? ttl;

  final LinkedHashMap<K, _CacheEntry<V>> _entries = LinkedHashMap();

  V? get(K key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (entry.isExpired(ttl: ttl)) {
      _entries.remove(key);
      return null;
    }
    _entries.remove(key);
    _entries[key] = entry;
    return entry.value;
  }

  void put(K key, V value) {
    _entries.remove(key);
    _entries[key] = _CacheEntry(value, DateTime.now());
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void clear() => _entries.clear();

  int get length => _entries.length;

  bool get isEmpty => _entries.isEmpty;
}

class _CacheEntry<V> {
  _CacheEntry(this.value, this.createdAt);

  final V value;
  final DateTime createdAt;

  bool isExpired({Duration? ttl, DateTime? now}) {
    final effectiveTtl = ttl;
    if (effectiveTtl == null) return false;
    final effectiveNow = now ?? DateTime.now();
    return effectiveNow.difference(createdAt) > effectiveTtl;
  }
}
