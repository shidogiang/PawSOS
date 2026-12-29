import 'dart:io';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class ReportRemoteDataSource {
  Future<void> submitReport({
    required File imageFile,
    required double lat,
    required double lng,
    required String animalType,
    required List<String> conditions,
    required String note,
  });

  Stream<List<AnimalReportModel>> streamMyReports();
  Future<void> deleteReport(String reportId);
  Future<void> updateReport({
    required String reportId,
    File? newImageFile,
    required String animalType,
    required List<String> conditions,
    required String note,
  });
}

class ReportRemoteDataSourceImpl implements ReportRemoteDataSource {
  final SupabaseClient supabaseClient;

  ReportRemoteDataSourceImpl(this.supabaseClient);

  @override
  Future<void> submitReport({
    required File imageFile, required double lat, required double lng,
    required String animalType, required List<String> conditions, required String note,
  }) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) throw Exception("Chưa đăng nhập");
    
    // 1. Upload ảnh báo cáo lên Storage
    final fileExt = imageFile.path.split('.').last;
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_$userId.$fileExt';
    await supabaseClient.storage.from('report_images').upload(fileName, imageFile);
    final imageUrl = supabaseClient.storage.from('report_images').getPublicUrl(fileName);

    // 2. Bắt buộc gọi RPC nguyên tử create_emergency_report (PostGIS ST_Project bán kính 200m - 450m)
    // Fail-closed: không ghi trực tiếp từ client xuống bảng để bảo toàn giao dịch nguyên tử và nhiễu tọa độ Server.
    try {
      await supabaseClient.rpc('create_emergency_report', params: {
        'p_animal_type': animalType,
        'p_conditions': conditions,
        'p_description': note,
        'p_image_url': imageUrl,
        'p_lat': lat,
        'p_lng': lng,
      });
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  @override
  Stream<List<AnimalReportModel>> streamMyReports() {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    return supabaseClient
        .from('animal_reports')
        .stream(primaryKey: ['id'])
        .eq('reporter_id', userId)
        .order('created_at', ascending: false)
        .map((list) => list.map((json) => AnimalReportModel.fromJson(json)).toList());
  }
  @override
  Future<void> deleteReport(String reportId) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) throw Exception("Chưa đăng nhập");

    final deleted = await supabaseClient
        .from('animal_reports')
        .delete()
        .eq('id', reportId)
        .eq('reporter_id', userId)
        .eq('status', 'OPEN')
        .select('id');

    if ((deleted as List).isEmpty) {
      throw Exception("Chỉ có thể xóa báo cáo đang ở trạng thái ĐANG CHỜ (OPEN) của chính bạn.");
    }
  }

  @override
  Future<void> updateReport({
    required String reportId, File? newImageFile,
    required String animalType, required List<String> conditions, required String note,
  }) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) throw Exception("Chưa đăng nhập");

    final updateData = {
      'animal_type': animalType,
      'conditions': conditions,
      'description': note,
    };

    // Nếu người dùng chọn chụp ảnh mới, up ảnh lên và cập nhật link
    if (newImageFile != null) {
      final fileExt = newImageFile.path.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_$userId.$fileExt';
      await supabaseClient.storage.from('report_images').upload(fileName, newImageFile);
      final newImageUrl = supabaseClient.storage.from('report_images').getPublicUrl(fileName);
      updateData['image_url'] = newImageUrl;
    }

    final updated = await supabaseClient
        .from('animal_reports')
        .update(updateData)
        .eq('id', reportId)
        .eq('reporter_id', userId)
        .eq('status', 'OPEN')
        .select('id');

    if ((updated as List).isEmpty) {
      throw Exception("Chỉ có thể chỉnh sửa báo cáo khi đang ở trạng thái ĐANG CHỜ (OPEN).");
    }
  }
}

