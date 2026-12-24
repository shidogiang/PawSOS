import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';

//  UI và BLoC chỉ giao tiếp với thằng này
class AnimalReportEntity extends Equatable {
  final String id;
  final String reporterId;
  final String? rescuerId;
  final String animalType;
  final List<String> conditions; 
  final String status; 
  final String description;
  final String imageUrl;
  final double? noiseLat;
  final double? noiseLng;
  final double? rescuerStartLat;
  final double? rescuerStartLng;
  final DateTime? claimedAt;
  final DateTime createdAt;

  const AnimalReportEntity({
    required this.id,
    required this.reporterId,
    this.rescuerId,
    required this.animalType,
    required this.conditions,
    required this.status,
    required this.description,
    required this.imageUrl,
    this.noiseLat,
    this.noiseLng,
    this.rescuerStartLat,
    this.rescuerStartLng,
    this.claimedAt,
    required this.createdAt,
  });

  String get title => animalType;

  /// Tính khoảng cách thực tế (mét) từ vị trí người dùng đến vùng nhiễu của ca SOS.
  /// Trả về `null` nếu chưa có GPS người dùng hoặc ca SOS chưa có tọa độ.
  double? distanceMetersFrom(LatLng? userLocation) {
    if (userLocation == null || noiseLat == null || noiseLng == null) {
      return null;
    }
    return const Distance().as(
      LengthUnit.Meter,
      userLocation,
      LatLng(noiseLat!, noiseLng!),
    );
  }

  /// Chuỗi hiển thị khoảng cách thực tế (VD: `~ 350 m` hoặc `~ 1.4 km`).
  String distanceLabelFrom(LatLng? userLocation) {
    final meters = distanceMetersFrom(userLocation);
    if (meters == null) return 'Chưa rõ vị trí';
    if (meters < 1000) return '~ ${meters.round()} m';
    return '~ ${(meters / 1000).toStringAsFixed(1)} km';
  }
  
  String get timeAgo {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}p trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    return '${diff.inDays} ngày trước';
  }

  @override
  List<Object?> get props => [
    id, reporterId, rescuerId, animalType, conditions, status, 
    description, imageUrl, noiseLat, noiseLng, rescuerStartLat, rescuerStartLng, claimedAt, createdAt
  ];
}