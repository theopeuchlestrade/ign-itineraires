import 'package:ign_itineraires/src/features/routing/domain/routing_models.dart';
import 'package:ign_itineraires/src/network_endpoints.dart';

class RouteLink {
  const RouteLink(this.start, this.destination, this.mode);

  final Place start;
  final Place destination;
  final TravelMode mode;

  Uri toUri() => Uri.https(
    NetworkEndpoints.officialMapHost,
    NetworkEndpoints.officialMapPath,
    {
      'start': '${start.latitude},${start.longitude}',
      'dest': '${destination.latitude},${destination.longitude}',
      'mode': mode.apiValue,
    },
  );

  static RouteLink? tryParse(Uri uri) {
    try {
      final params = uri.queryParametersAll;
      String? single(String key) =>
          params[key]?.length == 1 ? params[key]!.single : null;
      final mode = TravelMode.values
          .where((m) => m.apiValue == single('mode'))
          .firstOrNull;
      if (mode == null) return null;
      Place point(String key) {
        final parts = single(key)?.split(',');
        if (parts == null || parts.length != 2) throw const FormatException();
        final lat = double.parse(parts.first);
        final lon = double.parse(parts.last);
        return Place.fromJson({
          'latitude': lat,
          'longitude': lon,
          'label': '$lat, $lon',
        });
      }

      return RouteLink(point('start'), point('dest'), mode);
    } on FormatException {
      return null;
    }
  }
}
