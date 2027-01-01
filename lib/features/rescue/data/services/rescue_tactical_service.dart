import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MissionTacticalInfo {
  final String reporterName;
  final String? reporterPhone;
  final LatLng? exactLocation;

  const MissionTacticalInfo({
    required this.reporterName,
    this.reporterPhone,
    this.exactLocation,
  });
}

/// Dịch vụ tầng Data nạp thông tin liên hệ Người báo cáo & tọa độ Két sắt GPS
/// cho màn hình tác chiến cứu hộ (`ActiveRescueScreen`), tách biệt hoàn toàn truy vấn DB khỏi UI.
class RescueTacticalService {
  final SupabaseClient _client;

  RescueTacticalService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<MissionTacticalInfo> loadMissionInfo({
    required String reportId,
    required String reporterId,
    double? fallbackNoiseLat,
    double? fallbackNoiseLng,
  }) async {
    String reporterName = 'Người báo cáo';
    String? reporterPhone;
    LatLng? exactLocation;

    if (reporterId.isNotEmpty) {
      try {
        final userRow = await _client
            .from('users')
            .select('full_name, phone_number')
            .eq('id', reporterId)
            .maybeSingle();
        if (userRow != null) {
          final name = userRow['full_name']?.toString().trim();
          final phone = userRow['phone_number']?.toString().trim();
          if (name != null && name.isNotEmpty) reporterName = name;
          if (phone != null && phone.isNotEmpty) reporterPhone = phone;
        }
      } catch (e) {
        debugPrint('RescueTacticalService: Lỗi tải thông tin Người báo cáo: $e');
      }
    }

    try {
      final response = await _client
          .from('report_locations_secure')
          .select('exact_lat, exact_lng')
          .eq('report_id', reportId)
          .maybeSingle();

      if (response != null &&
          response['exact_lat'] != null &&
          response['exact_lng'] != null) {
        exactLocation = LatLng(
          (response['exact_lat'] as num).toDouble(),
          (response['exact_lng'] as num).toDouble(),
        );
      } else if (fallbackNoiseLat != null && fallbackNoiseLng != null) {
        exactLocation = LatLng(fallbackNoiseLat, fallbackNoiseLng);
      }
    } catch (e) {
      debugPrint('RescueTacticalService: Lỗi RLS Két sắt GPS: $e');
      if (fallbackNoiseLat != null && fallbackNoiseLng != null) {
        exactLocation = LatLng(fallbackNoiseLat, fallbackNoiseLng);
      }
    }

    return MissionTacticalInfo(
      reporterName: reporterName,
      reporterPhone: reporterPhone,
      exactLocation: exactLocation,
    );
  }
}
