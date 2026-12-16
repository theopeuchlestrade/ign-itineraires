import 'dart:convert';

import 'package:ign_itineraires/src/features/routing/domain/routing_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class LocalRouteStore {
  Future<List<Place>> loadFavorites();

  Future<void> saveFavorites(List<Place> favorites);

  Future<List<RecentRoute>> loadRecents();

  Future<void> saveRecents(List<RecentRoute> recents);

  Future<bool> loadHistoryEnabled();

  Future<void> saveHistoryEnabled(bool enabled);

  Future<List<String>> loadSearches();

  Future<void> saveSearches(List<String> queries);

  Future<void> clearRecents();

  Future<bool> loadVoiceEnabled();

  Future<void> saveVoiceEnabled(bool enabled);

  Future<Place?> loadLastStart();

  Future<void> saveLastStart(Place? place);

  Future<Place?> loadLastDestination();

  Future<void> saveLastDestination(Place? place);

  Future<TravelMode?> loadLastMode();

  Future<void> saveLastMode(TravelMode? mode);

  Future<void> clearLastPlanningState();
}

class LocalStoreException implements Exception {
  const LocalStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SharedPreferencesRouteStore implements LocalRouteStore {
  static const _favoritesKey = 'favorite_places_v1';
  static const _searchesKey = 'recent_searches_v1';
  static const _recentsKey = 'recent_routes_v1';
  static const _historyEnabledKey = 'route_history_enabled_v1';
  static const _voiceEnabledKey = 'navigation_voice_enabled_v1';
  static const _lastStartKey = 'last_planning_start_v1';
  static const _lastDestinationKey = 'last_planning_destination_v1';
  static const _lastModeKey = 'last_planning_mode_v1';

  @override
  Future<List<Place>> loadFavorites() async {
    final preferences = await SharedPreferences.getInstance();
    return _decodeItems(
      preferences.getStringList(_favoritesKey),
      Place.fromJson,
    ).toList(growable: false);
  }

  @override
  Future<void> saveFavorites(List<Place> favorites) async {
    final preferences = await SharedPreferences.getInstance();
    _requireSaved(
      await preferences.setStringList(
        _favoritesKey,
        favorites.map((place) => jsonEncode(place.toJson())).toList(),
      ),
    );
  }

  @override
  Future<List<RecentRoute>> loadRecents() async {
    final preferences = await SharedPreferences.getInstance();
    return _decodeItems(
      preferences.getStringList(_recentsKey),
      RecentRoute.fromJson,
    ).toList(growable: false);
  }

  @override
  Future<void> saveRecents(List<RecentRoute> recents) async {
    final preferences = await SharedPreferences.getInstance();
    _requireSaved(
      await preferences.setStringList(
        _recentsKey,
        recents.map((route) => route.encode()).toList(),
      ),
    );
  }

  @override
  Future<bool> loadHistoryEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_historyEnabledKey) ?? false;
  }

  @override
  Future<void> saveHistoryEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    _requireSaved(await preferences.setBool(_historyEnabledKey, enabled));
  }

  @override
  Future<List<String>> loadSearches() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getStringList(_searchesKey) ?? const [];
  }

  @override
  Future<void> saveSearches(List<String> queries) async {
    final preferences = await SharedPreferences.getInstance();
    _requireSaved(await preferences.setStringList(_searchesKey, queries));
  }

  @override
  Future<void> clearRecents() async {
    final preferences = await SharedPreferences.getInstance();
    _requireSaved(await preferences.remove(_searchesKey));
    _requireSaved(await preferences.remove(_recentsKey));
  }

  @override
  Future<bool> loadVoiceEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_voiceEnabledKey) ?? true;
  }

  @override
  Future<void> saveVoiceEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    _requireSaved(await preferences.setBool(_voiceEnabledKey, enabled));
  }

  @override
  Future<Place?> loadLastStart() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_lastStartKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      return Place.fromJson(json);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<void> saveLastStart(Place? place) async {
    final preferences = await SharedPreferences.getInstance();
    if (place == null) {
      _requireSaved(await preferences.remove(_lastStartKey));
    } else {
      _requireSaved(
        await preferences.setString(_lastStartKey, jsonEncode(place.toJson())),
      );
    }
  }

  @override
  Future<Place?> loadLastDestination() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_lastDestinationKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      return Place.fromJson(json);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<void> saveLastDestination(Place? place) async {
    final preferences = await SharedPreferences.getInstance();
    if (place == null) {
      _requireSaved(await preferences.remove(_lastDestinationKey));
    } else {
      _requireSaved(
        await preferences.setString(
          _lastDestinationKey,
          jsonEncode(place.toJson()),
        ),
      );
    }
  }

  @override
  Future<TravelMode?> loadLastMode() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_lastModeKey);
    if (raw == null) return null;
    try {
      return TravelMode.values.byName(raw);
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<void> saveLastMode(TravelMode? mode) async {
    final preferences = await SharedPreferences.getInstance();
    if (mode == null) {
      _requireSaved(await preferences.remove(_lastModeKey));
    } else {
      _requireSaved(await preferences.setString(_lastModeKey, mode.name));
    }
  }

  @override
  Future<void> clearLastPlanningState() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_lastStartKey);
    await preferences.remove(_lastDestinationKey);
    await preferences.remove(_lastModeKey);
  }

  Iterable<T> _decodeItems<T>(
    List<String>? values,
    T Function(Map<String, dynamic> json) decode,
  ) sync* {
    for (final value in values ?? const <String>[]) {
      try {
        final json = jsonDecode(value);
        if (json is! Map<String, dynamic>) continue;
        yield decode(json);
      } on FormatException {
        // Ignore obsolete or corrupted local entries.
      } on TypeError {
        // Ignore obsolete or corrupted local entries.
      } on ArgumentError {
        // Ignore obsolete or corrupted local entries.
      }
    }
  }

  void _requireSaved(bool saved) {
    if (!saved) {
      throw const LocalStoreException(
        'Les données locales n’ont pas pu être enregistrées.',
      );
    }
  }
}
