import 'package:flutter_test/flutter_test.dart';
import 'package:ign_itineraires/src/features/routing/domain/route_link.dart';
import 'package:ign_itineraires/src/features/routing/domain/routing_models.dart';
import 'package:ign_itineraires/src/features/routing/presentation/routing_controller.dart';

import 'support/fakes.dart';
import 'support/test_fixtures.dart';

void main() {
  for (final mode in TravelMode.values) {
    test('round trips coordinates and ${mode.name} without labels', () {
      final uri = RouteLink(parisStart, parisDestination, mode).toUri();
      expect(uri.origin, 'https://theopeuchlestrade.github.io');
      expect(uri.path, '/ign-itineraires/');
      expect(uri.queryParameters, {
        'start': '${parisStart.latitude},${parisStart.longitude}',
        'dest': '${parisDestination.latitude},${parisDestination.longitude}',
        'mode': mode.name,
      });
      final link = RouteLink.tryParse(Uri.parse(uri.toString()))!;
      expect(link.start.point, parisStart.point);
      expect(link.destination.point, parisDestination.point);
      expect(link.mode, mode);
    });
  }

  test('ignores incomplete, ambiguous or invalid links', () {
    for (final query in [
      '',
      'start=0,0&dest=1,1',
      'start=0,0&mode=car',
      'start=0,0&dest=1,1&mode=bike',
      'start=0,0&dest=1,1&mode=car&mode=pedestrian',
      for (final bad in [
        '1',
        'a,b',
        '1,2,3',
        'NaN,2',
        '1,Infinity',
        '91,2',
        '0,-181',
      ])
        'start=$bad&dest=1,1&mode=car',
    ]) {
      expect(RouteLink.tryParse(Uri.parse('/?$query')), isNull, reason: query);
    }
  });

  test('link overrides saved planning without overwriting it', () async {
    final harness = TestAppHarness();
    addTearDown(harness.dispose);
    final controller = RoutingController(
      harness.api,
      harness.location,
      harness.store,
    );
    addTearDown(controller.dispose);
    harness.store.lastStart = parisStart;
    harness.store.lastDestination = parisDestination;
    harness.store.lastMode = TravelMode.car;
    await controller.initialize(
      link: RouteLink.tryParse(
        Uri.parse('/?start=-1,2&dest=3,-4&mode=pedestrian'),
      ),
    );
    expect(controller.start!.label, '-1.0, 2.0');
    expect(controller.destination!.label, '3.0, -4.0');
    expect(controller.mode, TravelMode.pedestrian);
    expect(controller.route, isNull);
    expect(harness.store.lastStart, parisStart);
    expect(harness.store.lastDestination, parisDestination);
    expect(harness.store.lastMode, TravelMode.car);
  });
}
