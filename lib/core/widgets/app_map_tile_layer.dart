import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Tầng bản đồ chuẩn dùng chung cho toàn hệ thống Paws SOS (User App & Admin App).
/// - Nguồn chính: OpenStreetMap Standard (miễn phí, không cần API key, đầy đủ tên đường Việt Nam)
///   kèm User-Agent định danh chuẩn để không bị chặn.
/// - Nguồn dự phòng tự động (`fallbackUrl`): Esri World Street Map (không cần API key).
class AppMapTileLayer {
  AppMapTileLayer._();

  static const String primaryUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const String fallbackUrlTemplate =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}';

  static const Map<String, String> defaultHeaders = {
    'User-Agent': 'PawsSOS-RescueApp/1.0 (+https://github.com/shidogiang/PawSOS)',
  };

  static TileLayer build({bool isAdmin = false}) {
    // Lưu ý flutter_map v8+: TileLayer gọi `tileProvider.headers.putIfAbsent(...)` trong constructor.
    // Bắt buộc truyền Map có thể thay đổi (non-const), nếu truyền const Map sẽ ném
    // UnsupportedError("Cannot modify unmodifiable map") làm màn hình bị xám toàn bộ.
    return TileLayer(
      urlTemplate: primaryUrlTemplate,
      fallbackUrl: fallbackUrlTemplate,
      maxNativeZoom: 19,
      maxZoom: 20,
      userAgentPackageName: isAdmin ? 'vn.pawssos.admin' : 'vn.pawssos.app',
      tileProvider: NetworkTileProvider(
        headers: Map<String, String>.of(defaultHeaders),
      ),
      errorTileCallback: (tile, error, stackTrace) {
        debugPrint('Map tile load error (${tile.coordinates}): $error');
      },
    );
  }
}
