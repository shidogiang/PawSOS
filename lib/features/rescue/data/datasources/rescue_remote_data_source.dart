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
    double? rescuerLat,
    double? rescuerLng,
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
    double? rescuerLat,
    double? rescuerLng,
  }) async {
    if (rescuerLat == null || rescuerLng == null) {
      throw Exception(
        'Location Required: Không xác định được vị trí GPS hiện tại để xác minh bạn đã có mặt tại hiện trường.',
      );
    }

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
        'p_rescuer_lat': rescuerLat,
        'p_rescuer_lng': rescuerLng,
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
      // Bắt buộc gọi RPC bảo mật cancel_rescue_mission (fail-closed: luôn đo khoảng cách PostGIS & áp dụng phạt trên Server)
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
      throw Exception(e.message);
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }
}
