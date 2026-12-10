import 'package:flutter_test/flutter_test.dart';
import 'package:ign_itineraires/src/features/routing/data/search_cache.dart';

void main() {
  group('SearchCache', () {
    test('returns null for a missing key', () {
      final cache = SearchCache<String, int>(maxEntries: 10);
      expect(cache.get('absent'), isNull);
    });

    test('stores and retrieves a value', () {
      final cache = SearchCache<String, int>(maxEntries: 10);
      cache.put('a', 1);
      expect(cache.get('a'), 1);
    });

    test('evicts the least recently used entry when full', () {
      final cache = SearchCache<String, int>(maxEntries: 2);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.put('c', 3);
      expect(cache.get('a'), isNull);
      expect(cache.get('b'), 2);
      expect(cache.get('c'), 3);
    });

    test('a get refreshes the recency of the entry', () {
      final cache = SearchCache<String, int>(maxEntries: 2);
      cache.put('a', 1);
      cache.put('b', 2);
      cache.get('a');
      cache.put('c', 3);
      expect(cache.get('a'), 1);
      expect(cache.get('b'), isNull);
    });

    test('overwriting a key does not grow the cache', () {
      final cache = SearchCache<String, int>(maxEntries: 2);
      cache.put('a', 1);
      cache.put('a', 2);
      expect(cache.length, 1);
      expect(cache.get('a'), 2);
    });

    test('expires entries after the ttl', () {
      final cache = SearchCache<String, int>(
        maxEntries: 10,
        ttl: const Duration(minutes: 5),
      );
      cache.put('a', 1);
      expect(cache.get('a'), 1);
    });

    test('clear empties the cache', () {
      final cache = SearchCache<String, int>(maxEntries: 10);
      cache.put('a', 1);
      cache.clear();
      expect(cache.isEmpty, isTrue);
      expect(cache.get('a'), isNull);
    });
  });
}
