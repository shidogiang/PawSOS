import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/domain/repositories/vet_clinic_repository.dart';

class VetClinicRepositoryImpl implements VetClinicRepository {
  static const String _fileName = 'paws_sos_saved_vet_clinics.json';
  static const List<String> _overpassEndpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  Future<File> _getStorageFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  @override
  Future<List<VetClinicModel>> searchNearbyVets({
    required double lat,
    required double lng,
    double radiusMeters = 8000,
  }) async {
    final radiusInt = radiusMeters.round();
    final query =
        '[out:json][timeout:8];(node["amenity"="veterinary"](around:$radiusInt,$lat,$lng);way["amenity"="veterinary"](around:$radiusInt,$lat,$lng););out center;';

    Map<String, dynamic>? payload;
    for (final endpoint in _overpassEndpoints) {
      try {
        final response = await http
            .post(
              Uri.parse(endpoint),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'User-Agent': 'paw_sos_app',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 9));

        if (response.statusCode == 200) {
          payload = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
          break;
        }
      } catch (_) {
        // Thử tiếp mirror tiếp theo
      }
    }

    if (payload == null) {
      throw Exception(
        'Không thể tải danh sách tự động lúc này. Bạn có thể bấm "Tìm trên Google" để tra cứu nhanh.',
      );
    }

    final elements = (payload['elements'] as List?) ?? const [];
    final origin = LatLng(lat, lng);
    const distanceCalc = Distance();
    final clinics = <VetClinicModel>[];

    for (final raw in elements) {
      if (raw is! Map) continue;
      final tags = (raw['tags'] is Map)
          ? Map<String, dynamic>.from(raw['tags'] as Map)
          : <String, dynamic>{};

      final cLat = (raw['lat'] as num?)?.toDouble() ??
          ((raw['center'] is Map) ? (raw['center']['lat'] as num?)?.toDouble() : null);
      final cLng = (raw['lon'] as num?)?.toDouble() ??
          ((raw['center'] is Map) ? (raw['center']['lon'] as num?)?.toDouble() : null);

      if (cLat == null || cLng == null) continue;

      final name = tags['name']?.toString().trim();
      final displayName = (name != null && name.isNotEmpty) ? name : 'Phòng khám Thú y';

      final addressParts = <String>[
        if (tags['addr:housenumber'] != null) tags['addr:housenumber'].toString(),
        if (tags['addr:street'] != null) tags['addr:street'].toString(),
        if (tags['addr:suburb'] != null) tags['addr:suburb'].toString(),
        if (tags['addr:district'] != null) tags['addr:district'].toString(),
        if (tags['addr:city'] != null) tags['addr:city'].toString(),
      ];
      final fullAddr = tags['addr:full']?.toString().trim();
      final address = (fullAddr != null && fullAddr.isNotEmpty)
          ? fullAddr
          : addressParts.join(', ');

      final phone = (tags['phone'] ?? tags['contact:phone'] ?? tags['mobile'] ?? '')
          .toString()
          .trim();
      final hours = (tags['opening_hours'] ?? '').toString().trim();
      final km = distanceCalc.as(LengthUnit.Meter, origin, LatLng(cLat, cLng)) / 1000.0;

      clinics.add(
        VetClinicModel(
          id: 'osm_${raw['type']}_${raw['id']}',
          name: displayName,
          address: address,
          phone: phone,
          lat: cLat,
          lng: cLng,
          openingHours: hours,
          isOpenNow: VetClinicModel.evaluateOpenNow(hours),
          distanceKm: km,
        ),
      );
    }

    // Ưu tiên nơi đang mở cửa, sau đó sắp xếp theo khoảng cách gần nhất
    clinics.sort((a, b) {
      final aOpen = a.isOpenNow == true ? 0 : 1;
      final bOpen = b.isOpenNow == true ? 0 : 1;
      if (aOpen != bOpen) return aOpen.compareTo(bOpen);
      return (a.distanceKm ?? 999).compareTo(b.distanceKm ?? 999);
    });

    return clinics;
  }

  @override
  Future<List<VetClinicModel>> getSavedClinics() async {
    try {
      final file = await _getStorageFile();
      if (!await file.exists()) return [];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => VetClinicModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeSavedClinics(List<VetClinicModel> list) async {
    final file = await _getStorageFile();
    await file.writeAsString(jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  @override
  Future<void> saveClinic(VetClinicModel clinic) async {
    final current = await getSavedClinics();
    final filtered = current.where((c) => c.id != clinic.id).toList();
    filtered.insert(0, clinic);
    await _writeSavedClinics(filtered);
  }

  @override
  Future<void> removeSavedClinic(String clinicId) async {
    final current = await getSavedClinics();
    final filtered = current.where((c) => c.id != clinicId).toList();
    await _writeSavedClinics(filtered);
  }
}
