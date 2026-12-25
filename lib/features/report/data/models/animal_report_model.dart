import '../../domain/entities/animal_report_entity.dart';

// Parse JSON từ Supabase
class AnimalReportModel extends AnimalReportEntity {
  const AnimalReportModel({
    required super.id,
    required super.reporterId,
    super.rescuerId,
    required super.animalType,
    required super.conditions,
    required super.status,
    required super.description,
    required super.imageUrl,
    super.noiseLat,
    super.noiseLng,
    super.rescuerStartLat,
    super.rescuerStartLng,
    super.claimedAt,
    required super.createdAt,
  });

  factory AnimalReportModel.fromJson(Map<String, dynamic> json) {
    return AnimalReportModel(
      id: json['id'] ?? '',
      reporterId: json['reporter_id'] ?? '',
      rescuerId: json['rescuer_id'],
      animalType: json['animal_type'] ?? 'Không rõ',
      // Ép kiểu dynamic list thành List<String> cho cột conditions
      conditions: json['conditions'] != null 
          ? List<String>.from(json['conditions']) 
          : [],
      status: json['status'] ?? 'OPEN',
      description: json['description'] ?? '',
      imageUrl: json['image_url'] ?? '',
      noiseLat: json['noise_lat'] != null ? (json['noise_lat'] as num).toDouble() : null,
      noiseLng: json['noise_lng'] != null ? (json['noise_lng'] as num).toDouble() : null,
      rescuerStartLat: json['rescuer_start_lat'] != null ? (json['rescuer_start_lat'] as num).toDouble() : null,
      rescuerStartLng: json['rescuer_start_lng'] != null ? (json['rescuer_start_lng'] as num).toDouble() : null,
      claimedAt: json['claimed_at'] != null ? DateTime.tryParse(json['claimed_at'].toString()) : null,
      createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : DateTime.now(),
    );
  }
}