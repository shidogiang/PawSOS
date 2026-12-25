import 'dart:io';
import 'dart:math';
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

    // 2. Gọi RPC nguyên tử create_emergency_report (PostGIS ST_Project bán kính 200m - 450m)
    // Đảm bảo 100% con vật nằm trong vòng tròn 500m, không bao giờ lộ vị trí thật (< 200m)
    // và ghi đồng thời animal_reports + report_locations_secure trong 1 transaction.
    try {
      await supabaseClient.rpc('create_emergency_report', params: {
        'p_animal_type': animalType,
        'p_conditions': conditions,
        'p_description': note,
        'p_image_url': imageUrl,
        'p_lat': lat,
        'p_lng': lng,
      });
      return;
    } on PostgrestException catch (e) {
      // Nếu lỗi nghiệp vụ (VD: Account Restricted / Unauthorized), ném thẳng ra UI
      if (e.message.contains('Account Restricted') || e.message.contains('Unauthorized')) {
        throw Exception(e.message);
      }
      // Fallback sang thuật toán tọa độ cực phía client nếu RPC chưa khả dụng
    }

    // 3. Fallback: THUẬT TOÁN TẠO NHIỄU TỌA ĐỘ CỰC (r ∈ [200m, 450m], có quy đổi cos(lat))
    final random = Random();
    final radiusMeters = 200.0 + (random.nextDouble() * 250.0); // [200m, 450m] < 500m
    final angleRadians = random.nextDouble() * 2 * pi;

    final latOffset = (radiusMeters * cos(angleRadians)) / 111320.0;
    final cosLat = cos(lat * pi / 180.0).abs().clamp(0.01, 1.0);
    final lngOffset = (radiusMeters * sin(angleRadians)) / (111320.0 * cosLat);

    final noiseLat = lat + latOffset;
    final noiseLng = lng + lngOffset;

    // Đẩy thông tin nhiễu lên bảng Công Khai (animal_reports)
    final response = await supabaseClient.from('animal_reports').insert({
      'reporter_id': userId,
      'animal_type': animalType,
      'conditions': conditions,
      'description': note,
      'image_url': imageUrl,
      'noise_lat': noiseLat,
      'noise_lng': noiseLng,
      'status': 'OPEN'
    }).select('id').single();

    final reportId = response['id'];

    // Khóa tọa độ thật vào bảng chuẩn report_locations_secure
    await supabaseClient.from('report_locations_secure').insert({
      'report_id': reportId,
      'exact_lat': lat,
      'exact_lng': lng,
    });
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

