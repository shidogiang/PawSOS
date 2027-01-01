import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class DrivingRouteResult {
  final List<LatLng> points;
  final String distanceText;
  final String durationText;

  const DrivingRouteResult({
    required this.points,
    required this.distanceText,
    required this.durationText,
  });
}

/// Dịch vụ chuẩn hóa Reverse Geocoding (Nominatim) & Dẫn đường (OSRM) theo nguyên lý SRP.
/// Tách hoàn toàn tầng gọi HTTP ngoài ra khỏi các Widget UI (`HomeScreen`, `ActiveRescueScreen`).
class GeocodingRoutingService {
  GeocodingRoutingService._();

  static final GeocodingRoutingService instance = GeocodingRoutingService._();

  static const Map<String, String> _defaultHeaders = {
    'User-Agent': 'PawsSOS-RescueApp/1.0 (+https://github.com/shidogiang/PawSOS)',
  };

  Future<String> reverseGeocodeAddress(double lat, double lng) async {
    final fallbackCoords = '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lng&zoom=18&addressdetails=1',
      );
      final response = await http
          .get(url, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final address = data is Map ? data['address'] : null;
        if (address is Map) {
          final road = address['road'] ?? address['pedestrian'];
          final suburb = address['suburb'] ?? address['quarter'] ?? address['neighbourhood'];
          final city = address['city'] ?? address['town'] ?? address['county'] ?? address['state'];

          final parts = <String>[];
          if (road != null) parts.add(road.toString());
          if (suburb != null) parts.add(suburb.toString());
          if (city != null) parts.add(city.toString());

          final formatted = parts.join(', ');
          if (formatted.isNotEmpty) return formatted;
        }
      }
    } catch (e) {
      debugPrint('GeocodingRoutingService.reverseGeocodeAddress error: $e');
    }
    return fallbackCoords;
  }

  Future<DrivingRouteResult?> fetchDrivingRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final start = '${origin.longitude},${origin.latitude}';
    final end = '${destination.longitude},${destination.latitude}';
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/$start;$end?overview=full&geometries=geojson',
    );

    try {
      final response = await http
          .get(url, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final routes = data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final firstRoute = routes.first as Map<String, dynamic>;
          final geometry = firstRoute['geometry']['coordinates'] as List;
          final points = geometry
              .map((coord) => LatLng((coord[1] as num).toDouble(), (coord[0] as num).toDouble()))
              .toList();

          final distance = firstRoute['distance'] as num;
          final duration = firstRoute['duration'] as num;
          final distText = distance > 1000
              ? '${(distance / 1000).toStringAsFixed(1)} km'
              : '${distance.toStringAsFixed(0)} m';
          final durText = '${(duration / 60).ceil()} phút';

          return DrivingRouteResult(
            points: points,
            distanceText: distText,
            durationText: durText,
          );
        }
      }
    } catch (e) {
      debugPrint('GeocodingRoutingService.fetchDrivingRoute error: $e');
    }
    return null;
  }
}
