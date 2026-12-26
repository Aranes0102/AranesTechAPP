import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../config.dart';

class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isOfflineFallback,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final bool isOfflineFallback;
}

double distanceMetersBetween(LatLng a, LatLng b) {
  const r = 6371000.0;
  final dLat = (b.latitude - a.latitude) * math.pi / 180;
  final dLng = (b.longitude - a.longitude) * math.pi / 180;
  final lat1 = a.latitude * math.pi / 180;
  final lat2 = b.latitude * math.pi / 180;
  final sinLat = math.sin(dLat / 2);
  final sinLng = math.sin(dLng / 2);
  final h = sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLng * sinLng;
  return 2 * r * math.asin(math.min(1, math.sqrt(h)));
}

double bearingDegrees(LatLng from, LatLng to) {
  final lat1 = from.latitude * math.pi / 180;
  final lat2 = to.latitude * math.pi / 180;
  final dLng = (to.longitude - from.longitude) * math.pi / 180;
  final y = math.sin(dLng) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  final deg = math.atan2(y, x) * 180 / math.pi;
  return (deg + 360) % 360;
}

String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

String formatEta(double seconds) {
  final mins = math.max(1, (seconds / 60).round());
  if (mins < 60) return '$mins min';
  final h = mins ~/ 60;
  final m = mins % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

List<List<double>> simplifyRouteForPing(List<LatLng> points, {int maxPoints = 80}) {
  if (points.isEmpty) return const [];
  if (points.length <= maxPoints) {
    return points
        .map((p) => [
              double.parse(p.latitude.toStringAsFixed(5)),
              double.parse(p.longitude.toStringAsFixed(5)),
            ])
        .toList();
  }
  final out = <List<double>>[];
  final step = (points.length - 1) / (maxPoints - 1);
  for (var i = 0; i < maxPoints; i++) {
    final idx = (i * step).round().clamp(0, points.length - 1);
    final p = points[idx];
    out.add([
      double.parse(p.latitude.toStringAsFixed(5)),
      double.parse(p.longitude.toStringAsFixed(5)),
    ]);
  }
  return out;
}

class RoutingService {
  RoutingService({required this.osrmBaseUrl, Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 8),
              ),
            );

  final String osrmBaseUrl;
  final Dio _dio;

  Future<RouteResult> fetchRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    try {
      final cleanBase = osrmBaseUrl.endsWith('/')
          ? osrmBaseUrl.substring(0, osrmBaseUrl.length - 1)
          : osrmBaseUrl;
      final url =
          '$cleanBase/route/v1/driving/${origin.longitude},${origin.latitude};${destination.longitude},${destination.latitude}'
          '?overview=full&geometries=geojson';
      final res = await _dio.get<Map<String, dynamic>>(url);
      final routes = res.data?['routes'];
      if (routes is List && routes.isNotEmpty) {
        final first = routes.first as Map;
        final geom = first['geometry'] as Map?;
        final coords = geom?['coordinates'];
        if (coords is List && coords.length >= 2) {
          final pts = coords
              .whereType<List>()
              .where((c) => c.length >= 2)
              .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
              .toList();
          final dist = (first['distance'] as num?)?.toDouble() ??
              distanceMetersBetween(origin, destination);
          final dur = (first['duration'] as num?)?.toDouble() ?? (dist / 8.3);
          return RouteResult(
            points: pts,
            distanceMeters: dist,
            durationSeconds: dur,
            isOfflineFallback: false,
          );
        }
      }
    } catch (_) {
      // Offline / rate-limit fallback below.
    }
    final straight = distanceMetersBetween(origin, destination);
    return RouteResult(
      points: [origin, destination],
      distanceMeters: straight,
      durationSeconds: straight / 8.3,
      isOfflineFallback: true,
    );
  }
}

final routingServiceProvider = Provider<RoutingService>((ref) {
  final cfg = ref.watch(appConfigProvider);
  return RoutingService(osrmBaseUrl: cfg.osrmBaseUrl);
});
