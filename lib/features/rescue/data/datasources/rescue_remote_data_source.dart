import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';

class CancelMissionResult {
  final bool success;
  final bool isEnRoute;
  final double movedMeters;
  final int penaltyPoints;
  final int? newTrustScore;
  final String message;

  const CancelMissionResult({
    required this.success,
    required this.isEnRoute,
    required this.movedMeters,
    required this.penaltyPoints,
    this.newTrustScore,
    required this.message,
  });

  factory CancelMissionResult.fromJson(Map<String, dynamic> json) {
    return CancelMissionResult(
      success: json['success'] == true,
      isEnRoute: json['is_en_route'] == true,
      movedMeters: (json['moved_meters'] as num?)?.toDouble() ?? 0.0,
      penaltyPoints: (json['penalty_points'] as num?)?.toInt() ?? 0,
      newTrustScore: (json['new_trust_score'] as num?)?.toInt(),
      message: json['message']?.toString() ?? 'Đã hủy nhiệm vụ cứu hộ.',
    );
  }
}

abstract class RescueRemoteDataSource {
  Future<List<AnimalReportModel>> getRadarReports();
  Future<bool> acceptMission(String reportId, {double? startLat, double? startLng});
  Future<AnimalReportModel?> getOngoingMission();
  Future<bool> completeMission({
    required String reportId,
    required dynamic imageFile,
    required String resultStatus,
    required String note,
  });
  Future<CancelMissionResult> cancelMission({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  });
}

class RescueRemoteDataSourceImpl implements RescueRemoteDataSource {
  final SupabaseClient supabaseClient;

  RescueRemoteDataSourceImpl(this.supabaseClient);

  @override
  Future<List<AnimalReportModel>> getRadarReports() async {
    final response = await supabaseClient
        .from('radar_reports')
        .select()
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => AnimalReportModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  @override
  Future<bool> acceptMission(
    String reportId, {
    double? startLat,
    double? startLng,
  }) async {
    try {
      final response = await supabaseClient.rpc('accept_rescue_mission', params: {
        'p_report_id': reportId,
        'p_start_lat': startLat,
        'p_start_lng': startLng,
      });
      return response == true;
    } on PostgrestException catch (e) {
      // Nếu DB chưa chạy v3_hybrid_security.sql (chỉ có 1 tham số p_report_id), fallback gọi bản 1 tham số
      if (e.code == 'PGRST202' || e.message.contains('Could not find the function')) {
        final fallbackResponse = await supabaseClient.rpc('accept_rescue_mission', params: {
          'p_report_id': reportId,
        });
        return fallbackResponse == true;
      }
      throw Exception(e.message);
    }
  }

  @override
  Future<AnimalReportModel?> getOngoingMission() async {
    try {
      final userId = supabaseClient.auth.currentUser?.id;
      if (userId == null) {
        return null;
      }

      final response = await supabaseClient
          .from('animal_reports')
          .select()
          .eq('status', 'IN_PROGRESS')
          .eq('rescuer_id', userId)
          .order('created_at', ascending: false)
          .limit(1);

      if (response.isNotEmpty) {
        final data = Map<String, dynamic>.from(response[0]);
        return AnimalReportModel.fromJson(data);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  @override
  Future<bool> completeMission({
    required String reportId,
    required dynamic imageFile,
    required String resultStatus,
    required String note,
  }) async {
    try {
      final fileExt = imageFile.path.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_$reportId.$fileExt';

      await supabaseClient.storage
          .from('rescue_images')
          .upload('confirmations/$fileName', imageFile);

      final imageUrl = supabaseClient.storage
          .from('rescue_images')
          .getPublicUrl('confirmations/$fileName');

      final response = await supabaseClient.rpc('complete_rescue_mission', params: {
        'p_report_id': reportId,
        'p_image_url': imageUrl,
        'p_result': resultStatus,
        'p_note': note,
      });
      return response == true;
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception('Lỗi hệ thống khi hoàn tất: ${e.toString().replaceAll('Exception: ', '')}');
    }
  }

  @override
  Future<CancelMissionResult> cancelMission({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  }) async {
    try {
      // Ưu tiên gọi RPC bảo mật cancel_rescue_mission (tính khoảng cách PostGIS & tự động phạt nếu hủy giữa đường)
      final response = await supabaseClient.rpc('cancel_rescue_mission', params: {
        'p_report_id': reportId,
        'p_cancel_lat': cancelLat,
        'p_cancel_lng': cancelLng,
        'p_fallback_start_lat': fallbackStartLat,
        'p_fallback_start_lng': fallbackStartLng,
        'p_reason': reason,
      });

      if (response is Map) {
        return CancelMissionResult.fromJson(Map<String, dynamic>.from(response));
      }

      return const CancelMissionResult(
        success: true,
        isEnRoute: false,
        movedMeters: 0,
        penaltyPoints: 0,
        message: 'Đã hủy nhiệm vụ thành công.',
      );
    } on PostgrestException catch (e) {
      // Nếu DB chưa chạy v3_hybrid_security.sql -> fallback cập nhật an toàn có lọc rescuer_id & status = IN_PROGRESS
      if (e.code == 'PGRST202' || e.message.contains('Could not find the function')) {
        final userId = supabaseClient.auth.currentUser?.id;
        if (userId == null) throw Exception('Chưa đăng nhập.');

        double movedMeters = 0;
        if (fallbackStartLat != null &&
            fallbackStartLng != null &&
            cancelLat != null &&
            cancelLng != null) {
          movedMeters = const Distance().as(
            LengthUnit.Meter,
            LatLng(fallbackStartLat, fallbackStartLng),
            LatLng(cancelLat, cancelLng),
          );
        }
        final isEnRoute = movedMeters >= 50.0;

        final updated = await supabaseClient
            .from('animal_reports')
            .update({
              'status': 'OPEN',
              'rescuer_id': null,
              'rescue_note': isEnRoute
                  ? 'Hủy giữa đường (di chuyển ${movedMeters.round()}m)${reason != null && reason.isNotEmpty ? ' - $reason' : ''}'
                  : 'Hủy tại vị trí xuất phát (di chuyển ${movedMeters.round()}m)',
            })
            .eq('id', reportId)
            .eq('rescuer_id', userId)
            .eq('status', 'IN_PROGRESS')
            .select('id');

        if ((updated as List).isEmpty) {
          throw Exception('Không có quyền hủy ca này hoặc ca không còn ở trạng thái IN_PROGRESS.');
        }

        return CancelMissionResult(
          success: true,
          isEnRoute: isEnRoute,
          movedMeters: movedMeters,
          penaltyPoints: isEnRoute ? -15 : 0,
          message: isEnRoute
              ? 'Đã hủy ca giữa đường (di chuyển ${movedMeters.round()}m). Lưu ý: Hãy chạy supabase/v3_hybrid_security.sql để kích hoạt trừ -15 điểm tự động trên Server!'
              : 'Đã hủy ca tại vị trí xuất phát (di chuyển ${movedMeters.round()}m < 50m). Không bị trừ điểm.',
        );
      }
      throw Exception(e.message);
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }
}
