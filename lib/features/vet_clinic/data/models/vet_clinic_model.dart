import 'package:equatable/equatable.dart';

class VetClinicModel extends Equatable {
  final String id;
  final String name;
  final String address;
  final String phone;
  final double? lat;
  final double? lng;
  final String openingHours;
  final bool? isOpenNow;
  final double? distanceKm;
  final String note;
  final bool isCustomSaved;

  const VetClinicModel({
    required this.id,
    required this.name,
    this.address = '',
    this.phone = '',
    this.lat,
    this.lng,
    this.openingHours = '',
    this.isOpenNow,
    this.distanceKm,
    this.note = '',
    this.isCustomSaved = false,
  });

  /// Đánh giá sơ bộ trạng thái mở cửa từ chuỗi `opening_hours` chuẩn OpenStreetMap.
  static bool? evaluateOpenNow(String rawHours) {
    final h = rawHours.trim();
    if (h.isEmpty) return null;
    if (h == '24/7' || h.toLowerCase().contains('24/7')) return true;

    final match = RegExp(r'(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})').firstMatch(h);
    if (match == null) return null;

    final openH = int.tryParse(match.group(1) ?? '');
    final openM = int.tryParse(match.group(2) ?? '');
    final closeH = int.tryParse(match.group(3) ?? '');
    final closeM = int.tryParse(match.group(4) ?? '');
    if (openH == null || openM == null || closeH == null || closeM == null) return null;

    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final startMin = openH * 60 + openM;
    final endMin = closeH * 60 + closeM;

    if (endMin >= startMin) {
      return nowMin >= startMin && nowMin <= endMin;
    }
    // Mở qua đêm (VD: 18:00-06:00)
    return nowMin >= startMin || nowMin <= endMin;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'phone': phone,
        'lat': lat,
        'lng': lng,
        'opening_hours': openingHours,
        'note': note,
        'is_custom_saved': isCustomSaved,
      };

  factory VetClinicModel.fromJson(Map<String, dynamic> json) {
    final hours = json['opening_hours']?.toString() ?? '';
    return VetClinicModel(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: json['name']?.toString() ?? 'Phòng khám thú y',
      address: json['address']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      openingHours: hours,
      isOpenNow: evaluateOpenNow(hours),
      note: json['note']?.toString() ?? '',
      isCustomSaved: json['is_custom_saved'] == true,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        address,
        phone,
        lat,
        lng,
        openingHours,
        isOpenNow,
        distanceKm,
        note,
        isCustomSaved,
      ];
}
