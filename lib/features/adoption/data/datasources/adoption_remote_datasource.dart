import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/adoption_tracking_model.dart';

class AdoptionSyncResult {
  final List<AdoptionTrackingModel> trackings;
  final List<AnimalReportModel> otherRescues;
  final Duration serverTimeOffset;
  final int newlyPenalizedWeeks;
  final int totalDeductedPoints;

  const AdoptionSyncResult({
    required this.trackings,
    this.otherRescues = const [],
    this.serverTimeOffset = Duration.zero,
    this.newlyPenalizedWeeks = 0,
    this.totalDeductedPoints = 0,
  });
}

class AdoptionSubmitResult {
  final bool success;
  final int submittedWeek;
  final String trackingStatus;
  final bool allWeeksCompleted;
  final String message;

  const AdoptionSubmitResult({
    required this.success,
    required this.submittedWeek,
    required this.trackingStatus,
    required this.allWeeksCompleted,
    required this.message,
  });
}

abstract class AdoptionRemoteDataSource {
  Future<AdoptionSyncResult> getMyTrackingsWithSync();
  Future<AdoptionSubmitResult> submitWeeklyImage({
    required String trackingId,
    required int week,
    required dynamic imageFile,
  });
  Future<Map<String, int>> getActivityStats();
}

class AdoptionRemoteDataSourceImpl implements AdoptionRemoteDataSource {
  final SupabaseClient supabaseClient;

  AdoptionRemoteDataSourceImpl(this.supabaseClient);

  @override
  Future<AdoptionSyncResult> getMyTrackingsWithSync() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      throw Exception("Vui lòng đăng nhập để xem tiến độ nhận nuôi.");
    }

    Duration serverOffset = Duration.zero;
    int newlyPenalized = 0;
    int totalDeducted = 0;

    // 1. Gọi RPC đồng bộ giờ Server, đọc cờ demo_mode_enabled từ system_settings & tự động phạt tuần trễ hạn
    try {
      final syncRes = await supabaseClient.rpc('sync_adoption_overdue_penalties', params: {
        'p_is_demo_mode': AppConfig.effectiveDemoMode,
      });
      if (syncRes is Map) {
        if (syncRes['demo_mode_enabled'] is bool) {
          AppConfig.setServerDemoMode(syncRes['demo_mode_enabled'] as bool);
        }
        final serverNowStr = syncRes['server_now']?.toString();
        if (serverNowStr != null) {
          final serverNow = DateTime.tryParse(serverNowStr)?.toUtc();
          if (serverNow != null) {
            serverOffset = serverNow.difference(DateTime.now().toUtc());
          }
        }
        newlyPenalized = (syncRes['newly_penalized_weeks'] as num?)?.toInt() ?? 0;
        totalDeducted = (syncRes['total_deducted_points'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {
      try {
        final timeRes = await supabaseClient.rpc('get_server_time');
        if (timeRes != null) {
          final serverNow = DateTime.tryParse(timeRes.toString())?.toUtc();
          if (serverNow != null) {
            serverOffset = serverNow.difference(DateTime.now().toUtc());
          }
        }
      } catch (_) {}
    }

    // 2. Lấy dữ liệu tracking JOIN animal_reports (an toàn null-safe chống crash cả list - Lỗi 7)
    final response = await supabaseClient
        .from('adoption_tracking')
        .select('*, animal_reports(animal_type, image_url)')
        .eq('adopter_id', userId)
        .order('created_at', ascending: false);

    final trackings = (response as List).map((raw) {
      final json = Map<String, dynamic>.from(raw);
      final model = AdoptionTrackingModel.fromJson(json);
      final reportMap = json['animal_reports'] is Map
          ? Map<String, dynamic>.from(json['animal_reports'] as Map)
          : null;
      model.petName = reportMap?['animal_type']?.toString() ?? 'Thú cưng cứu hộ';
      model.petImageUrl = reportMap?['image_url']?.toString();
      return model;
    }).toList();

    // 3. Lấy thêm lịch sử các ca cứu hộ khác (VD: Bé đã bỏ chạy / Mất dấu / Đã tử vong) chưa nằm trong hồ sơ nhận nuôi
    final trackedReportIds = trackings.map((t) => t.reportId).toSet();
    final otherRescues = <AnimalReportModel>[];
    try {
      final pastRes = await supabaseClient
          .from('animal_reports')
          .select()
          .eq('rescuer_id', userId)
          .inFilter('status', ['RESOLVED', 'LOST'])
          .order('created_at', ascending: false);

      for (final raw in (pastRes as List)) {
        final model = AnimalReportModel.fromJson(Map<String, dynamic>.from(raw));
        if (!trackedReportIds.contains(model.id)) {
          otherRescues.add(model);
        }
      }
    } catch (_) {}

    return AdoptionSyncResult(
      trackings: trackings,
      otherRescues: otherRescues,
      serverTimeOffset: serverOffset,
      newlyPenalizedWeeks: newlyPenalized,
      totalDeductedPoints: totalDeducted,
    );
  }

  @override
  Future<AdoptionSubmitResult> submitWeeklyImage({
    required String trackingId,
    required int week,
    required dynamic imageFile,
  }) async {
    try {
      final fileExt = imageFile.path.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_week$week.$fileExt';

      await supabaseClient.storage
          .from('adoption_images')
          .upload('$trackingId/$fileName', imageFile);

      final imageUrl = supabaseClient.storage
          .from('adoption_images')
          .getPublicUrl('$trackingId/$fileName');

      // Bắt buộc gọi RPC bảo mật chống gian lận theo giờ Server (fail-closed: không ghi trực tiếp xuống bảng)
      final rpcRes = await supabaseClient.rpc('submit_adoption_weekly_photo', params: {
        'p_tracking_id': trackingId,
        'p_image_url': imageUrl,
        'p_is_demo_mode': AppConfig.effectiveDemoMode,
      });

      if (rpcRes is Map) {
        if (rpcRes['demo_mode_enabled'] is bool) {
          AppConfig.setServerDemoMode(rpcRes['demo_mode_enabled'] as bool);
        }
        return AdoptionSubmitResult(
          success: rpcRes['success'] == true,
          submittedWeek: (rpcRes['submitted_week'] as num?)?.toInt() ?? week,
          trackingStatus: rpcRes['tracking_status']?.toString() ?? 'IN_PROGRESS',
          allWeeksCompleted: rpcRes['all_weeks_completed'] == true,
          message: rpcRes['message']?.toString() ?? 'Đã nộp ảnh Tuần $week thành công!',
        );
      }

      throw Exception('Phản hồi không hợp lệ từ thủ tục submit_adoption_weekly_photo.');
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  @override
  Future<Map<String, int>> getActivityStats() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return {'rescued': 0, 'reported': 0};

    try {
      final rescued = await supabaseClient
          .from('animal_reports')
          .select('id')
          .eq('rescuer_id', userId)
          .eq('status', 'RESOLVED');

      final reported = await supabaseClient
          .from('animal_reports')
          .select('id')
          .eq('reporter_id', userId);

      return {
        'rescued': (rescued as List).length,
        'reported': (reported as List).length,
      };
    } catch (e) {
      return {'rescued': 0, 'reported': 0};
    }
  }
}
