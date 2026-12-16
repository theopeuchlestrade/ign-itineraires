import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ign_itineraires/src/features/routing/data/device_location_service.dart';
import 'package:ign_itineraires/src/features/routing/data/geoplateforme_api.dart';
import 'package:ign_itineraires/src/features/routing/data/local_route_store.dart';
import 'package:ign_itineraires/src/features/routing/domain/navigation_models.dart';
import 'package:ign_itineraires/src/features/routing/domain/routing_models.dart';
import 'package:ign_itineraires/src/features/routing/presentation/routing_controller.dart';

import 'support/fakes.dart';
import 'support/test_fixtures.dart';

void main() {
  late TestAppHarness harness;
  late RoutingController controller;

  setUp(() {
    harness = TestAppHarness();
    controller = RoutingController(
      harness.api,
      harness.location,
      harness.store,
    );
  });

  tearDown(() async {
    controller.dispose();
    await harness.dispose();
  });

  test('keeps only ten distinct queries while opted in', () async {
    await controller.search('Bordeaux');
    await Future<void>.delayed(Duration.zero);
    expect(harness.store.searches, isEmpty);
    await controller.setHistoryEnabled(true);
    for (var i = 0; i < 11; i++) {
      await controller.search('Rue $i');
    }
    await controller.search('  RUE 3 ');
    await Future<void>.delayed(Duration.zero);
    expect(controller.searches, [
      'RUE 3',
      for (var i = 10; i > 0; i--)
        if (i != 3) 'Rue $i',
    ]);
    expect(harness.store.searches, controller.searches);
    await controller.setHistoryEnabled(false);
    expect(harness.store.searches, isEmpty);
    expect(controller.searches, isEmpty);
  });

  test('clearing history removes loaded and pending searches', () async {
    harness.store.historyEnabled = true;
    harness.store.searches = ['Lyon'];
    await controller.initialize();
    expect(controller.searches, ['Lyon']);
    await controller.search('Paris');
    await controller.clearRecents();
    expect(controller.searches, isEmpty);
    expect(harness.store.searches, isEmpty);
  });

  test('initializes local data without requesting GPS permission', () async {
    harness.store.favorites = [parisDestination];
    harness.store.historyEnabled = true;
    harness.store.recents = [
      RecentRoute(
        start: parisStart,
        destination: parisDestination,
        mode: TravelMode.car,
        distanceMeters: 1000,
        durationSeconds: 600,
        createdAt: DateTime.utc(2026),
      ),
    ];

    await controller.initialize();

    expect(controller.start, isNull);
    expect(controller.favorites, [parisDestination]);
    expect(controller.recents, hasLength(1));
    expect(harness.location.currentPositionCalls, 0);
  });

  test(
    'requests GPS only after the explicit current-position action',
    () async {
      await controller.initialize();
      expect(harness.location.currentPositionCalls, 0);

      await controller.useCurrentLocation();

      expect(controller.start, routeStartPosition.asPlace);
      expect(harness.location.currentPositionCalls, 1);
    },
  );

  test('opens the appropriate recovery settings after GPS failure', () async {
    harness.location.error = const DeviceLocationException(
      'GPS bloqué',
      recovery: LocationRecovery.openAppSettings,
    );

    await controller.useCurrentLocation();
    await controller.recoverLocation();

    expect(harness.location.openAppSettingsCalls, 1);
    expect(controller.message, contains('Revenez'));
  });

  test('search delegates to the address service', () async {
    final results = await controller.search('Bastille');

    expect(results, [parisDestination]);
    expect(harness.api.searchCalls, 1);
  });

  test('calculates without retaining history by default', () async {
    controller
      ..setStart(parisStart)
      ..setDestination(parisDestination);

    await controller.calculate();

    expect(controller.route, urbanRoute);
    expect(harness.api.lastMode, TravelMode.car);
    expect(controller.recents, isEmpty);
    expect(harness.store.recents, isEmpty);
  });

  test('swaps endpoints and invalidates the calculated route', () async {
    controller
      ..setStart(parisStart)
      ..setDestination(parisDestination);
    await controller.calculate();

    controller.swapEndpoints();

    expect(controller.start, parisDestination);
    expect(controller.destination, parisStart);
    expect(controller.route, isNull);
    expect(controller.calculating, isFalse);
  });

  test('stores and erases recent routes only after opt-in', () async {
    controller
      ..setStart(parisStart)
      ..setDestination(parisDestination);
    await controller.setHistoryEnabled(true);

    await controller.calculate();

    expect(controller.recents, hasLength(1));
    expect(harness.store.recents, hasLength(1));

    await controller.setHistoryEnabled(false);

    expect(controller.recents, isEmpty);
    expect(harness.store.recents, isEmpty);
  });

  test('adds and removes a destination favorite', () async {
    controller.setDestination(parisDestination);

    await controller.toggleDestinationFavorite();
    expect(controller.destinationIsFavorite, isTrue);
    expect(harness.store.favorites, [parisDestination]);

    await controller.toggleDestinationFavorite();
    expect(controller.destinationIsFavorite, isFalse);
    expect(harness.store.favorites, isEmpty);
  });

  test(
    'ignores a second favorite mutation while persistence is pending',
    () async {
      controller.setDestination(parisDestination);
      final gate = Completer<void>();
      harness.store.saveFavoritesGate = gate;

      final first = controller.toggleDestinationFavorite();
      final second = controller.toggleDestinationFavorite();

      expect(controller.favoriteMutationInProgress, isTrue);
      expect(controller.destinationIsFavorite, isTrue);
      expect(harness.store.saveFavoritesCalls, 1);
      gate.complete();
      await Future.wait([first, second]);

      expect(controller.favoriteMutationInProgress, isFalse);
      expect(harness.store.favorites, [parisDestination]);
    },
  );

  test('rolls back a favorite when local persistence fails', () async {
    controller.setDestination(parisDestination);
    harness.store.saveFavoritesError = const LocalStoreException('disk full');

    await controller.toggleDestinationFavorite();

    expect(controller.destinationIsFavorite, isFalse);
    expect(controller.message, contains('favori'));
    expect(controller.messageIsError, isTrue);
  });

  test(
    'keeps a calculated route when recent-history persistence fails',
    () async {
      controller
        ..setStart(parisStart)
        ..setDestination(parisDestination);
      await controller.setHistoryEnabled(true);
      harness.store.saveRecentsError = const LocalStoreException('disk full');

      await controller.calculate();

      expect(controller.route, urbanRoute);
      expect(controller.recents, isEmpty);
      expect(controller.message, contains('historique'));
      expect(controller.messageIsError, isFalse);
    },
  );

  test('does not change history preference when persistence fails', () async {
    harness.store.saveHistoryError = const LocalStoreException('disk full');

    await controller.setHistoryEnabled(true);

    expect(controller.historyEnabled, isFalse);
    expect(controller.messageIsError, isTrue);
  });

  test(
    'ignores a second history mutation while persistence is pending',
    () async {
      final gate = Completer<void>();
      harness.store.saveHistoryGate = gate;

      final first = controller.setHistoryEnabled(true);
      final second = controller.setHistoryEnabled(true);

      expect(controller.historyMutationInProgress, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(harness.store.saveHistoryCalls, 1);
      gate.complete();
      await Future.wait([first, second]);

      expect(controller.historyMutationInProgress, isFalse);
      expect(controller.historyEnabled, isTrue);
      expect(harness.store.historyEnabled, isTrue);
    },
  );

  test('keeps history enabled when clearing persisted recents fails', () async {
    await controller.setHistoryEnabled(true);
    harness.store.clearRecentsError = const LocalStoreException('disk full');

    await controller.setHistoryEnabled(false);

    expect(controller.historyEnabled, isTrue);
    expect(harness.store.historyEnabled, isTrue);
    expect(controller.messageIsError, isTrue);
  });

  test(
    'surfaces route service errors without storing a recent route',
    () async {
      harness.api.routeError = const GeoplateformeException(
        'Service indisponible',
      );
      controller
        ..setStart(parisStart)
        ..setDestination(parisDestination);
      await controller.setHistoryEnabled(true);

      await controller.calculate();

      expect(controller.route, isNull);
      expect(controller.message, 'Service indisponible');
      expect(controller.messageIsError, isTrue);
      expect(harness.store.recents, isEmpty);
    },
  );

  test('exposes an immediate retry for a retryable route failure', () async {
    harness.api.routeError = const GeoplateformeException(
      'Connexion impossible',
      kind: GeoplateformeFailureKind.offline,
    );
    controller
      ..setStart(parisStart)
      ..setDestination(parisDestination);

    await controller.calculate();

    expect(controller.routeRetryAvailable, isTrue);
    expect(controller.canRetryRoute, isTrue);
    expect(controller.routeRetryLabel, 'Réessayer');

    harness.api.routeError = null;
    await controller.calculate();
    expect(controller.route, urbanRoute);
    expect(controller.routeRetryAvailable, isFalse);
  });

  test('does not offer retry for a route that cannot be found', () async {
    harness.api.routeError = const GeoplateformeException(
      'Aucun itinéraire',
      kind: GeoplateformeFailureKind.noRoute,
    );
    controller
      ..setStart(parisStart)
      ..setDestination(parisDestination);

    await controller.calculate();

    expect(controller.routeRetryAvailable, isFalse);
    expect(controller.canRetryRoute, isFalse);
  });

  test(
    'requires both endpoints and invalidates a route when mode changes',
    () async {
      await controller.calculate();
      expect(controller.message, 'Choisissez un départ et une arrivée.');

      controller
        ..setStart(parisStart)
        ..setDestination(parisDestination);
      await controller.calculate();
      expect(controller.route, urbanRoute);

      controller.setMode(TravelMode.pedestrian);
      expect(controller.route, isNull);
      expect(controller.mode, TravelMode.pedestrian);
    },
  );

  test('restores a recent route and clears stored recents', () async {
    final recent = RecentRoute(
      start: parisStart,
      destination: parisDestination,
      mode: TravelMode.pedestrian,
      distanceMeters: 1000,
      durationSeconds: 600,
      createdAt: DateTime.utc(2026),
    );
    harness.store.recents = [recent];
    harness.store.historyEnabled = true;
    await controller.initialize();

    controller.restoreRecent(recent);
    expect(controller.start, parisStart);
    expect(controller.destination, parisDestination);
    expect(controller.mode, TravelMode.pedestrian);

    await controller.clearRecents();
    expect(controller.recents, isEmpty);
    expect(harness.store.recents, isEmpty);
  });

  test('deletes stale recents when history was not enabled', () async {
    harness.store.recents = [
      RecentRoute(
        start: parisStart,
        destination: parisDestination,
        mode: TravelMode.car,
        distanceMeters: 1000,
        durationSeconds: 600,
        createdAt: DateTime.utc(2026),
      ),
    ];

    await controller.initialize();

    expect(controller.historyEnabled, isFalse);
    expect(controller.recents, isEmpty);
    expect(harness.store.recents, isEmpty);
  });

  test('ignores a route response after the destination changes', () async {
    await controller.initialize();
    controller.setStart(parisStart);
    controller.setDestination(parisDestination);
    final pending = Completer<RoutePlan>();
    harness.api.pendingRoute = pending;

    final calculation = controller.calculate();
    await Future<void>.delayed(Duration.zero);
    controller.setDestination(reunionDestination);
    pending.complete(urbanRoute);
    await calculation;

    expect(controller.destination, reunionDestination);
    expect(controller.route, isNull);
    expect(controller.calculating, isFalse);
  });

  test('persists the planning state after a successful calculation', () async {
    await controller.initialize();
    controller
      ..setStart(parisStart)
      ..setDestination(parisDestination);

    await controller.calculate();

    expect(harness.store.saveLastPlanningStateCalls, 3);
    expect(harness.store.lastStart, parisStart);
    expect(harness.store.lastDestination, parisDestination);
    expect(harness.store.lastMode, TravelMode.car);
  });

  test('restores the last planning state on initialize', () async {
    harness.store.lastStart = parisStart;
    harness.store.lastDestination = parisDestination;
    harness.store.lastMode = TravelMode.pedestrian;

    await controller.initialize();

    expect(controller.start, parisStart);
    expect(controller.destination, parisDestination);
    expect(controller.mode, TravelMode.pedestrian);
  });
}
