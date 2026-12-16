import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ign_itineraires/src/features/routing/data/geoplateforme_api.dart';
import 'package:ign_itineraires/src/features/routing/domain/routing_models.dart';

void main() {
  test('searches places with the official completion contract', () async {
    final api = GeoplateformeApi(
      client: MockClient((request) async {
        expect(request.url.path, '/geocodage/completion/');
        expect(request.url.queryParameters['text'], 'rue de la paix');
        expect(request.url.queryParameters.containsKey('lonlat'), isFalse);
        return http.Response(
          '{"status":"OK","results":[{"x":2.33,"y":48.86,'
          '"fulltext":"Rue de la Paix, Paris"}]}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final results = await api.searchPlaces('rue de la paix');

    expect(results, hasLength(1));
    expect(results.single.label, 'Rue de la Paix, Paris');
  });

  test(
    'does not call completion for a query shorter than three characters',
    () async {
      var calls = 0;
      final api = GeoplateformeApi(
        client: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );

      expect(await api.searchPlaces('ab'), isEmpty);
      expect(calls, 0);
    },
  );

  test('sends route coordinates in a POST body instead of the URL', () async {
    final api = GeoplateformeApi(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/navigation/itineraire');
        expect(request.url.query, isEmpty);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['start'], '2.0,48.0');
        expect(body['end'], '3.0,49.0');
        expect(body['profile'], 'pedestrian');
        expect(body['resource'], 'bdtopo-valhalla');
        return http.Response(
          '{"geometry":{"type":"LineString","coordinates":'
          '[[2.0,48.0],[3.0,49.0]]},"distance":1000,"duration":600}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final route = await api.calculateRoute(
      start: const Place(label: 'A', latitude: 48, longitude: 2),
      destination: const Place(label: 'B', latitude: 49, longitude: 3),
      mode: TravelMode.pedestrian,
    );

    expect(route.distanceMeters, 1000);
  });

  test('parses Valhalla road names returned as strings', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                [2.0, 48.0],
                [3.0, 49.0],
              ],
            },
            'distance': 1000,
            'duration': 600,
            'portions': [
              {
                'steps': [
                  {
                    'distance': 100,
                    'attributes': {'name': ' Rue de Rivoli '},
                    'instruction': {'type': 'turn', 'modifier': 'right'},
                  },
                ],
              },
            ],
          }),
          200,
        ),
      ),
    );

    final route = await api.calculateRoute(
      start: const Place(label: 'A', latitude: 48, longitude: 2),
      destination: const Place(label: 'B', latitude: 49, longitude: 3),
      mode: TravelMode.car,
    );

    expect(route.steps.single.roadName, 'Rue de Rivoli');
    expect(route.steps.single.instruction, contains('Rue de Rivoli'));
  });

  test('maps a 429 response to a useful domain exception', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response('', 429, headers: {'retry-after': '4'}),
      ),
    );

    expect(
      () => api.calculateRoute(
        start: const Place(label: 'A', latitude: 48, longitude: 2),
        destination: const Place(label: 'B', latitude: 49, longitude: 3),
        mode: TravelMode.car,
      ),
      throwsA(
        isA<GeoplateformeException>()
            .having(
              (error) => error.kind,
              'kind',
              GeoplateformeFailureKind.rateLimited,
            )
            .having(
              (error) => error.retryAfter,
              'retryAfter',
              const Duration(seconds: 4),
            ),
      ),
    );
  });

  test('maps server failures to a stable domain message', () async {
    final api = GeoplateformeApi(
      client: MockClient((_) async => http.Response('maintenance', 503)),
    );

    expect(
      () => api.searchPlaces('Paris'),
      throwsA(
        isA<GeoplateformeException>().having(
          (error) => error.message,
          'message',
          'Le service cartes.gouv.fr ne répond pas correctement.',
        ),
      ),
    );
  });

  test('rejects malformed JSON responses', () async {
    final api = GeoplateformeApi(
      client: MockClient((_) async => http.Response('not-json', 200)),
    );

    expect(
      () => api.searchPlaces('Paris'),
      throwsA(
        isA<GeoplateformeException>().having(
          (error) => error.message,
          'message',
          'Réponse inattendue du service cartes.gouv.fr.',
        ),
      ),
    );
  });

  test('rejects a valid JSON response whose root is not an object', () async {
    final api = GeoplateformeApi(
      client: MockClient((_) async => http.Response('[]', 200)),
    );

    expect(
      () => api.searchPlaces('Paris'),
      throwsA(isA<GeoplateformeException>()),
    );
  });

  test('turns request timeouts into a useful message', () async {
    final pending = Completer<http.Response>();
    final api = GeoplateformeApi(
      client: MockClient((_) => pending.future),
      requestTimeout: const Duration(milliseconds: 1),
    );

    expect(
      () => api.searchPlaces('Paris'),
      throwsA(
        isA<GeoplateformeException>().having(
          (error) => error.message,
          'message',
          'Le service cartes.gouv.fr met trop de temps à répondre.',
        ),
      ),
    );
  });

  test('accepts route steps with missing optional geometry', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response(
          '{"geometry":{"type":"LineString","coordinates":'
          '[[2.0,48.0],[3.0,49.0]]},"distance":1000,"duration":600,'
          '"portions":[{"steps":[{"distance":100,'
          '"instruction":{"type":"continue","modifier":"straight"}}]}]}',
          200,
        ),
      ),
    );

    final route = await api.calculateRoute(
      start: const Place(label: 'A', latitude: 48, longitude: 2),
      destination: const Place(label: 'B', latitude: 49, longitude: 3),
      mode: TravelMode.car,
    );

    expect(route.steps.single.points, isEmpty);
    expect(route.steps.single.instruction, 'Continuez tout droit');
  });

  test('rejects unsuccessful completion payloads', () async {
    final api = GeoplateformeApi(
      client: MockClient((_) async => http.Response('{"status":"ERROR"}', 200)),
    );

    expect(
      () => api.searchPlaces('Paris'),
      throwsA(
        isA<GeoplateformeException>().having(
          (error) => error.message,
          'message',
          contains('recherche d’adresse'),
        ),
      ),
    );
  });

  test('reports when no route geometry is returned', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response('{"distance":0,"duration":0}', 200),
      ),
    );

    expect(
      () => api.calculateRoute(
        start: const Place(label: 'A', latitude: 48, longitude: 2),
        destination: const Place(label: 'B', latitude: 49, longitude: 3),
        mode: TravelMode.car,
      ),
      throwsA(
        isA<GeoplateformeException>().having(
          (error) => error.message,
          'message',
          contains('Aucun itinéraire'),
        ),
      ),
    );
  });

  for (final (detail, kind, message) in [
    ('Failed host lookup: example.org', GeoplateformeFailureKind.dns, 'DNS'),
    ('net::ERR_NAME_NOT_RESOLVED', GeoplateformeFailureKind.dns, 'DNS'),
    (
      'Connection refused',
      GeoplateformeFailureKind.connectionRefused,
      'refuse la connexion',
    ),
    (
      'ECONNREFUSED',
      GeoplateformeFailureKind.connectionRefused,
      'refuse la connexion',
    ),
    (
      'CERTIFICATE_VERIFY_FAILED',
      GeoplateformeFailureKind.ssl,
      'Connexion sécurisée',
    ),
    ('SSL error', GeoplateformeFailureKind.ssl, 'Connexion sécurisée'),
    ('Connection timed out', GeoplateformeFailureKind.timeout, 'trop de temps'),
    (
      'Failed to fetch',
      GeoplateformeFailureKind.offline,
      'Connexion impossible',
    ),
  ]) {
    test('maps client error "$detail" to $kind', () async {
      final api = GeoplateformeApi(
        client: MockClient((_) => throw http.ClientException(detail)),
      );

      await expectLater(
        api.searchPlaces('Paris'),
        throwsA(
          isA<GeoplateformeException>()
              .having((error) => error.kind, 'kind', kind)
              .having((error) => error.message, 'message', contains(message)),
        ),
      );
    });
  }

  test('rejects invalid route coordinates and metrics', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response(
          '{"geometry":{"type":"LineString","coordinates":'
          '[[2.0,48.0],[999.0,49.0]]},"distance":-1,"duration":600}',
          200,
        ),
      ),
    );

    expect(
      () => api.calculateRoute(
        start: const Place(label: 'A', latitude: 48, longitude: 2),
        destination: const Place(label: 'B', latitude: 49, longitude: 3),
        mode: TravelMode.car,
      ),
      throwsA(
        isA<GeoplateformeException>().having(
          (error) => error.message,
          'message',
          contains('Réponse inattendue'),
        ),
      ),
    );
  });

  test(
    'serves repeated searches from the cache without a second HTTP call',
    () async {
      var calls = 0;
      final api = GeoplateformeApi(
        client: MockClient((request) async {
          calls++;
          return http.Response(
            '{"status":"OK","results":[{"x":2.33,"y":48.86,'
            '"fulltext":"Rue de la Paix, Paris"}]}',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );

      final first = await api.searchPlaces('rue de la paix');
      final second = await api.searchPlaces('  Rue de la Paix ');

      expect(calls, 1);
      expect(second.single.label, first.single.label);
    },
  );

  test('does not cache search errors', () async {
    var calls = 0;
    final api = GeoplateformeApi(
      client: MockClient((_) async {
        calls++;
        return http.Response('{"status":"ERROR"}', 200);
      }),
    );

    await expectLater(
      api.searchPlaces('Paris'),
      throwsA(isA<GeoplateformeException>()),
    );
    await expectLater(
      api.searchPlaces('Paris'),
      throwsA(isA<GeoplateformeException>()),
    );
    expect(calls, 2);
  });

  test('does not rate-limit the first route request', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response(
          '{"geometry":{"type":"LineString","coordinates":'
          '[[2.0,48.0],[3.0,49.0]]},"distance":1000,"duration":600}',
          200,
        ),
      ),
      minRouteRequestInterval: const Duration(seconds: 2),
    );

    final sw = Stopwatch()..start();
    await api.calculateRoute(
      start: const Place(label: 'A', latitude: 48, longitude: 2),
      destination: const Place(label: 'B', latitude: 49, longitude: 3),
      mode: TravelMode.car,
    );
    sw.stop();

    expect(sw.elapsedMilliseconds, lessThan(1500));
  });

  test('spaces consecutive route requests by the minimum interval', () async {
    final api = GeoplateformeApi(
      client: MockClient(
        (_) async => http.Response(
          '{"geometry":{"type":"LineString","coordinates":'
          '[[2.0,48.0],[3.0,49.0]]},"distance":1000,"duration":600}',
          200,
        ),
      ),
      minRouteRequestInterval: const Duration(milliseconds: 300),
    );

    final sw = Stopwatch()..start();
    await api.calculateRoute(
      start: const Place(label: 'A', latitude: 48, longitude: 2),
      destination: const Place(label: 'B', latitude: 49, longitude: 3),
      mode: TravelMode.car,
    );
    await api.calculateRoute(
      start: const Place(label: 'A', latitude: 48, longitude: 2),
      destination: const Place(label: 'B', latitude: 49, longitude: 3),
      mode: TravelMode.car,
    );
    sw.stop();

    expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(300));
  });

  test('does not rate-limit search requests', () async {
    var calls = 0;
    final api = GeoplateformeApi(
      client: MockClient((_) async {
        calls++;
        return http.Response(
          '{"status":"OK","results":[{"x":2.33,"y":48.86,'
          '"fulltext":"Rue de la Paix, Paris"}]}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      minRouteRequestInterval: const Duration(seconds: 2),
    );

    final sw = Stopwatch()..start();
    await api.searchPlaces('Paris');
    await api.searchPlaces('Lyon');
    sw.stop();

    expect(calls, 2);
    expect(sw.elapsedMilliseconds, lessThan(1500));
  });
}
