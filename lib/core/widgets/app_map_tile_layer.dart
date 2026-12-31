import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Tầng bản đồ chuẩn dùng chung cho toàn hệ thống Paws SOS (User App & Admin App).
/// Khắc phục lỗi màn hình xám trắng khi OpenStreetMap chặn User-Agent `flutter_map (...)` trên mạng di động:
/// - Nguồn chính: CartoDB Voyager (nhanh, sắc nét, hiển thị đầy đủ tên đường Việt Nam).
/// - Nguồn dự phòng tự động (`fallbackUrl`): Esri World Street Map.
class AppMapTileLayer {
  AppMapTileLayer._();

  static const String primaryUrlTemplate =
      'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';

  static const List<String> primarySubdomains = ['a', 'b', 'c', 'd'];

  static const String fallbackUrlTemplate =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}';

  static const Map<String, String> defaultHeaders = {
    'User-Agent': 'PawsSOS-RescueApp/1.0 (+https://github.com/shidogiang/PawSOS)',
  };

  static TileLayer build({bool isAdmin = false}) {
    return TileLayer(
      urlTemplate: primaryUrlTemplate,
      subdomains: primarySubdomains,
      fallbackUrl: fallbackUrlTemplate,
      maxNativeZoom: 19,
      maxZoom: 20,
      userAgentPackageName: isAdmin ? 'com.example.paw_sos.admin' : 'com.example.paw_sos',
      tileProvider: NetworkTileProvider(headers: defaultHeaders),
      errorTileCallback: (tile, error, stackTrace) {
        debugPrint('Map tile load error (${tile.coordinates}): $error');
      },
    );
  }
}
