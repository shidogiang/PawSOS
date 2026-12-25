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

    // 1. Gọi RPC đồng bộ giờ Server & tự động trừ điểm các tuần trễ hạn (Cơ chế Lai #2 + Lỗi 7)
    try {
      final syncRes = await supabaseClient.rpc('sync_adoption_overdue_penalties', params: {
        'p_is_demo_mode': AppConfig.isDemoMode,
      });
      if (syncRes is Map) {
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
      // Fallback lấy giờ Server nếu chưa chạy v3 SQL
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

      // Ưu tiên gọi RPC bảo mật chống gian lận theo giờ Server (Lỗi 7)
      try {
        final rpcRes = await supabaseClient.rpc('submit_adoption_weekly_photo', params: {
          'p_tracking_id': trackingId,
          'p_image_url': imageUrl,
          'p_is_demo_mode': AppConfig.isDemoMode,
        });

        if (rpcRes is Map) {
          return AdoptionSubmitResult(
            success: rpcRes['success'] == true,
            submittedWeek: (rpcRes['submitted_week'] as num?)?.toInt() ?? week,
            trackingStatus: rpcRes['tracking_status']?.toString() ?? 'IN_PROGRESS',
            allWeeksCompleted: rpcRes['all_weeks_completed'] == true,
            message: rpcRes['message']?.toString() ?? 'Đã nộp ảnh Tuần $week thành công!',
          );
        }
      } on PostgrestException catch (e) {
        if (e.code != 'PGRST202' && !e.message.contains('Could not find the function')) {
          throw Exception(e.message);
        }
      }

      // Fallback an toàn nếu user chưa chạy v3_hybrid_security.sql:
      // Vẫn kiểm tra đủ 4 ảnh mới cho COMPLETED, tuyệt đối không cho nhảy cóc lên Tuần 4!
      final existing = await supabaseClient
          .from('adoption_tracking')
          .select()
          .eq('id', trackingId)
          .single();

      final model = AdoptionTrackingModel.fromJson(Map<String, dynamic>.from(existing));
      if (model.isExpired()) {
        throw Exception('Hồ sơ theo dõi 4 tuần đã hết hạn, không thể nộp ảnh.');
      }

      final columnName = 'week_${week}_image';
      final w1 = week == 1 ? imageUrl : model.week1Image;
      final w2 = week == 2 ? imageUrl : model.week2Image;
      final w3 = week == 3 ? imageUrl : model.week3Image;
      final w4 = week == 4 ? imageUrl : model.week4Image;

      final allFour = (w1 != null && w1.isNotEmpty) &&
          (w2 != null && w2.isNotEmpty) &&
          (w3 != null && w3.isNotEmpty) &&
          (w4 != null && w4.isNotEmpty);

      final hasMissed = model.computeMissedWeeks().isNotEmpty;
      final newStatus = allFour ? 'COMPLETED' : (hasMissed ? 'OVERDUE' : 'IN_PROGRESS');

      await supabaseClient.from('adoption_tracking').update({
        columnName: imageUrl,
        'current_week': week,
        'tracking_status': newStatus,
        'is_overdue': newStatus == 'OVERDUE',
      }).eq('id', trackingId);

      return AdoptionSubmitResult(
        success: true,
        submittedWeek: week,
        trackingStatus: newStatus,
        allWeeksCompleted: allFour,
        message: allFour
            ? 'Chúc mừng! Bạn đã nộp đủ 4/4 tuần và hoàn thành theo dõi nhận nuôi.'
            : (week == 4 && !allFour
                ? 'Đã nộp ảnh Tuần 4, nhưng do thiếu tuần trước nên hồ sơ ở trạng thái TRỄ HẠN chờ Admin hậu kiểm!'
                : 'Tuyệt vời! Đã nộp ảnh Tuần $week thành công.'),
      );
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
