import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PlaceResult {
  final String displayName;
  final LatLng location;

  PlaceResult({required this.displayName, required this.location});
}

class RouteEstimate {
  final double distanceKm;
  final double durationMinutes;
  final List<LatLng> polylinePoints;

  RouteEstimate({
    required this.distanceKm,
    required this.durationMinutes,
    required this.polylinePoints,
  });
}

class MapService {
  static const Map<String, String> _headers = {
    'User-Agent': 'XeOmApp/1.0 (com.vip.xeom)',
  };

  /// Lấy địa chỉ chi tiết từ tọa độ (khi khách bấm định vị hoặc chạm bản đồ)
  static Future<String> reverseGeocode(LatLng point) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${point.latitude}&lon=${point.longitude}&accept-language=vi',
      );
      final res = await http.get(url, headers: _headers).timeout(
            const Duration(seconds: 8),
          );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final name = data['display_name']?.toString();
        if (name != null && name.isNotEmpty) return name;
      }
    } catch (_) {}
    return '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
  }

  /// Tìm danh sách địa điểm tại Việt Nam giống thanh tìm kiếm bản đồ
  static Future<List<PlaceResult>> searchPlaces(String query) async {
    if (query.trim().length < 2) return [];
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=jsonv2&countrycodes=vn&limit=5&accept-language=vi&q=${Uri.encodeQueryComponent(query)}',
      );
      final res = await http.get(url, headers: _headers).timeout(
            const Duration(seconds: 8),
          );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        return list.map((item) {
          final map = item as Map<String, dynamic>;
          return PlaceResult(
            displayName: map['display_name']?.toString() ?? '',
            location: LatLng(
              double.parse(map['lat'].toString()),
              double.parse(map['lon'].toString()),
            ),
          );
        }).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Tính quãng đường chạy xe thực tế theo đường bộ (OSRM) và vẽ đường đi
  static Future<RouteEstimate> calculateRoute(LatLng start, LatLng end) async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson',
      );
      final res = await http.get(url, headers: _headers).timeout(
            const Duration(seconds: 8),
          );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes.first as Map<String, dynamic>;
          final distanceMeters = (route['distance'] as num).toDouble();
          final durationSeconds = (route['duration'] as num).toDouble();
          final coords =
              ((route['geometry'] as Map<String, dynamic>)['coordinates']
                  as List<dynamic>);
          final points = coords
              .map((c) => LatLng(
                    (c[1] as num).toDouble(),
                    (c[0] as num).toDouble(),
                  ))
              .toList();
          return RouteEstimate(
            distanceKm: distanceMeters / 1000.0,
            durationMinutes: durationSeconds / 60.0,
            polylinePoints: points,
          );
        }
      }
    } catch (_) {}

    // Fallback: tính đường chim bay nếu mạng chập chờn
    const distanceCalc = Distance();
    final straightKm = distanceCalc.as(LengthUnit.Kilometer, start, end);
    return RouteEstimate(
      distanceKm: straightKm,
      durationMinutes: straightKm * 2.5,
      polylinePoints: [start, end],
    );
  }
}
