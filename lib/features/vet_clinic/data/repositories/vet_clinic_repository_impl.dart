import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/domain/repositories/vet_clinic_repository.dart';

class VetClinicRepositoryImpl implements VetClinicRepository {
  static const String _fileName = 'paws_sos_saved_vet_clinics.json';
  static const Map<String, String> _headers = {
    'User-Agent': 'paw_sos_app/1.0 (https://pawssos.local)',
  };

  Future<File> _getStorageFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  /// Quét dữ liệu phòng khám thú y THỰC TẾ 100% từ API miễn phí (không gắn cứng dữ liệu):
  /// Chạy song song Overpass + Nominatim + Photon (OpenStreetMap), sau đó gộp và lọc trùng.
  @override
  Future<List<VetClinicModel>> searchNearbyVets({
    required double lat,
    required double lng,
    double radiusMeters = 8000,
  }) async {
    final results = await Future.wait([
      _queryOverpass(lat: lat, lng: lng, radiusMeters: radiusMeters),
      _queryNominatim(lat: lat, lng: lng, radiusMeters: radiusMeters),
      _queryPhoton(lat: lat, lng: lng, radiusMeters: radiusMeters),
    ]);

    final merged = <VetClinicModel>[];
    for (final list in results) {
      for (final item in list) {
        final existingIdx = merged.indexWhere((e) => _isSameClinic(e, item));
        if (existingIdx == -1) {
          merged.add(item);
        } else {
          // Giữ bản ghi giàu thông tin hơn (ưu tiên có phone / openingHours / address dài hơn)
          merged[existingIdx] = _mergeClinicInfo(merged[existingIdx], item);
        }
      }
    }

    if (merged.isEmpty) {
      throw Exception(
        'Chưa tải được danh sách tự động quanh khu vực này. Hãy bấm "Google (Đang mở)" hoặc "Google Maps" phía trên để tra cứu trực tiếp.',
      );
    }

    // Ưu tiên nơi đang mở cửa, sau đó sắp xếp theo khoảng cách gần nhất
    merged.sort((a, b) {
      final aOpen = a.isOpenNow == true ? 0 : 1;
      final bOpen = b.isOpenNow == true ? 0 : 1;
      if (aOpen != bOpen) return aOpen.compareTo(bOpen);
      return (a.distanceKm ?? 999).compareTo(b.distanceKm ?? 999);
    });

    return merged;
  }

  Future<List<VetClinicModel>> _queryOverpass({
    required double lat,
    required double lng,
    required double radiusMeters,
  }) async {
    final radiusInt = radiusMeters.round();
    final query =
        '[out:json][timeout:6];(node["amenity"="veterinary"](around:$radiusInt,$lat,$lng);way["amenity"="veterinary"](around:$radiusInt,$lat,$lng););out center;';

    for (final endpoint in const [
      'https://overpass-api.de/api/interpreter',
      'https://overpass.kumi.systems/api/interpreter',
    ]) {
      try {
        final response = await http
            .post(
              Uri.parse(endpoint),
              headers: {
                ..._headers,
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 6));

        if (response.statusCode != 200) continue;

        final payload = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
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
        return clinics;
      } catch (_) {
        // Thử tiếp mirror
      }
    }
    return const [];
  }

  Future<List<VetClinicModel>> _queryNominatim({
    required double lat,
    required double lng,
    required double radiusMeters,
  }) async {
    try {
      final deltaLat = (radiusMeters / 111000.0).clamp(0.03, 0.2);
      final cosLat = math.cos(lat * math.pi / 180.0).abs().clamp(0.2, 1.0);
      final deltaLng = deltaLat / cosLat;
      final viewbox =
          '${(lng - deltaLng).toStringAsFixed(5)},${(lat + deltaLat).toStringAsFixed(5)},'
          '${(lng + deltaLng).toStringAsFixed(5)},${(lat - deltaLat).toStringAsFixed(5)}';

      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'jsonv2',
        'q': 'thú y',
        'bounded': '1',
        'viewbox': viewbox,
        'limit': '25',
        'extratags': '1',
        'addressdetails': '1',
      });

      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return const [];

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) return const [];

      final origin = LatLng(lat, lng);
      const distanceCalc = Distance();
      final maxKm = (radiusMeters / 1000.0) * 1.5;
      final clinics = <VetClinicModel>[];

      for (final raw in decoded) {
        if (raw is! Map) continue;
        final cLat = double.tryParse(raw['lat']?.toString() ?? '');
        final cLng = double.tryParse(raw['lon']?.toString() ?? '');
        if (cLat == null || cLng == null) continue;

        final km = distanceCalc.as(LengthUnit.Meter, origin, LatLng(cLat, cLng)) / 1000.0;
        if (km > maxKm) continue;

        final extra = raw['extratags'] is Map
            ? Map<String, dynamic>.from(raw['extratags'] as Map)
            : <String, dynamic>{};

        final rawName = raw['name']?.toString().trim() ?? '';
        final displayName = rawName.isNotEmpty ? rawName : 'Phòng khám Thú y';
        final fullAddress = raw['display_name']?.toString().trim() ?? '';
        final phone = (extra['phone'] ?? extra['contact:phone'] ?? extra['mobile'] ?? '')
            .toString()
            .trim();
        final hours = (extra['opening_hours'] ?? '').toString().trim();

        clinics.add(
          VetClinicModel(
            id: 'nom_${raw['osm_type'] ?? 'n'}_${raw['osm_id'] ?? raw['place_id']}',
            name: displayName,
            address: fullAddress,
            phone: phone,
            lat: cLat,
            lng: cLng,
            openingHours: hours,
            isOpenNow: VetClinicModel.evaluateOpenNow(hours),
            distanceKm: km,
          ),
        );
      }

      return clinics;
    } catch (_) {
      return const [];
    }
  }

  Future<List<VetClinicModel>> _queryPhoton({
    required double lat,
    required double lng,
    required double radiusMeters,
  }) async {
    try {
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': 'thú y',
        'lat': lat.toStringAsFixed(6),
        'lon': lng.toStringAsFixed(6),
        'limit': '20',
      });

      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return const [];

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['features'] is! List) return const [];

      final origin = LatLng(lat, lng);
      const distanceCalc = Distance();
      final maxKm = (radiusMeters / 1000.0) * 1.5;
      final clinics = <VetClinicModel>[];

      for (final raw in (decoded['features'] as List)) {
        if (raw is! Map) continue;
        final geom = raw['geometry'];
        final props = raw['properties'];
        if (geom is! Map || props is! Map) continue;
        final coords = geom['coordinates'];
        if (coords is! List || coords.length < 2) continue;

        final cLng = (coords[0] as num?)?.toDouble();
        final cLat = (coords[1] as num?)?.toDouble();
        if (cLat == null || cLng == null) continue;

        final km = distanceCalc.as(LengthUnit.Meter, origin, LatLng(cLat, cLng)) / 1000.0;
        if (km > maxKm) continue;

        final name = props['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;

        final addrParts = <String>[
          if (props['housenumber'] != null) props['housenumber'].toString(),
          if (props['street'] != null) props['street'].toString(),
          if (props['district'] != null) props['district'].toString(),
          if (props['city'] != null) props['city'].toString(),
        ];

        clinics.add(
          VetClinicModel(
            id: 'ph_${props['osm_type'] ?? 'n'}_${props['osm_id'] ?? name.hashCode}',
            name: name,
            address: addrParts.join(', '),
            lat: cLat,
            lng: cLng,
            distanceKm: km,
          ),
        );
      }

      return clinics;
    } catch (_) {
      return const [];
    }
  }

  bool _isSameClinic(VetClinicModel a, VetClinicModel b) {
    if (a.lat != null && a.lng != null && b.lat != null && b.lng != null) {
      final meters = const Distance().as(
        LengthUnit.Meter,
        LatLng(a.lat!, a.lng!),
        LatLng(b.lat!, b.lng!),
      );
      if (meters < 75) return true;
    }
    return a.name.toLowerCase().trim() == b.name.toLowerCase().trim() &&
        a.address.isNotEmpty &&
        a.address == b.address;
  }

  VetClinicModel _mergeClinicInfo(VetClinicModel primary, VetClinicModel incoming) {
    final bestAddress =
        incoming.address.length > primary.address.length ? incoming.address : primary.address;
    final bestPhone = primary.phone.isNotEmpty ? primary.phone : incoming.phone;
    final bestHours =
        primary.openingHours.isNotEmpty ? primary.openingHours : incoming.openingHours;

    return VetClinicModel(
      id: primary.id,
      name: primary.name == 'Phòng khám Thú y' && incoming.name != 'Phòng khám Thú y'
          ? incoming.name
          : primary.name,
      address: bestAddress,
      phone: bestPhone,
      lat: primary.lat ?? incoming.lat,
      lng: primary.lng ?? incoming.lng,
      openingHours: bestHours,
      isOpenNow: VetClinicModel.evaluateOpenNow(bestHours),
      distanceKm: primary.distanceKm ?? incoming.distanceKm,
      note: primary.note.isNotEmpty ? primary.note : incoming.note,
      isCustomSaved: primary.isCustomSaved || incoming.isCustomSaved,
    );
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
