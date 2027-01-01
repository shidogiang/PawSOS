import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/settings/app_settings_bloc.dart';
import 'package:paw_sos/core/settings/app_settings_repository.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/widgets/app_map_tile_layer.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/domain/repositories/vet_clinic_repository.dart';
import 'package:paw_sos/features/vet_clinic/presentation/bloc/vet_clinic_bloc.dart';
import 'package:paw_sos/features/vet_clinic/presentation/pages/vet_clinics_screen.dart';

class _InMemorySettingsRepo implements AppSettingsRepository {
  AppSettings stored = const AppSettings(themeMode: ThemeMode.system, radarRadiusKm: 5.0);

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings settings) async => stored = settings;
}

class _FakeGeolocatorPlatform extends GeolocatorPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestPermissionResult = LocationPermission.whileInUse;
  Position? lastKnownPosition;
  Position? currentPosition;
  bool currentPositionThrows = false;
  int getCurrentPositionCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => requestPermissionResult;

  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async =>
      lastKnownPosition;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async {
    getCurrentPositionCalls++;
    if (currentPositionThrows) {
      throw TimeoutException('Simulated indoor GPS timeout');
    }
    if (currentPosition != null) return currentPosition!;
    throw Exception('No fix');
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream<Position>.empty();
}

class _InMemoryVetRepo implements VetClinicRepository {
  final List<VetClinicModel> _saved = [];
  final List<VetClinicModel> nearby;

  _InMemoryVetRepo(this.nearby);

  @override
  Future<List<VetClinicModel>> searchNearbyVets({
    required double lat,
    required double lng,
    double radiusMeters = 8000,
  }) async =>
      nearby;

  @override
  Future<List<VetClinicModel>> getSavedClinics() async => List.unmodifiable(_saved);

  @override
  Future<void> saveClinic(VetClinicModel clinic) async {
    _saved.removeWhere((c) => c.id == clinic.id);
    _saved.insert(0, clinic);
  }

  @override
  Future<void> removeSavedClinic(String clinicId) async {
    _saved.removeWhere((c) => c.id == clinicId);
  }
}

Position _makePos(double lat, double lng, {DateTime? ts}) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: ts ?? DateTime.now(),
      accuracy: 10.0,
      altitude: 0.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );

void main() {
  group('Nhóm Hiệu năng, Không gian & E2E (TC-21, TC-22)', () {
    test(
      'TC-21: Hiệu năng lọc không gian bán kính 5 km (< 100 ms) & Fallback an toàn nén ảnh JPEG (NFR-01, NFR-02)',
      () async {
        // 1. Cấu hình bán kính Radar 5 km qua AppSettingsBloc
        final settingsRepo = _InMemorySettingsRepo();
        final settingsBloc = AppSettingsBloc(repository: settingsRepo);
        settingsBloc.add(const LoadAppSettings());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(settingsBloc.state.radarRadiusKm, equals(5.0));
        expect(settingsBloc.state.radarRadiusLabel, equals('5 km'));

        // Đảm bảo TileLayer (User & Admin) khởi tạo thành công không lỗi UnmodifiableMap
        final userTileLayer = AppMapTileLayer.build();
        final adminTileLayer = AppMapTileLayer.build(isAdmin: true);
        expect(userTileLayer.tileProvider.headers['User-Agent'], contains('PawsSOS'));
        expect(adminTileLayer.tileProvider.headers['User-Agent'], contains('PawsSOS'));
        userTileLayer.tileProvider.dispose();
        adminTileLayer.tileProvider.dispose();

        // 2. Benchmark lọc Haversine 1.000 ca SOS trong bán kính 5 km quanh (10.7769, 106.7009)
        const origin = LatLng(10.7769, 106.7009);
        const haversine = Distance();
        final reports = List.generate(1000, (i) {
          final isNear = i < 250;
          return AnimalReportModel(
            id: 'rep-$i',
            reporterId: 'u-$i',
            animalType: 'Chó',
            conditions: const ['Bị thương'],
            status: 'OPEN',
            description: 'SOS #$i',
            imageUrl: 'https://example.com/$i.jpg',
            noiseLat: isNear ? 10.7769 + (i * 0.0001) : 10.9500 + (i * 0.0001),
            noiseLng: 106.7009,
            createdAt: DateTime.utc(2026, 12, 23),
          );
        });

        final sw = Stopwatch()..start();
        final inRadius = reports.where((r) {
          if (r.noiseLat == null || r.noiseLng == null) return false;
          final km = haversine.as(
            LengthUnit.Kilometer,
            origin,
            LatLng(r.noiseLat!, r.noiseLng!),
          );
          return km <= settingsBloc.state.radarRadiusKm;
        }).toList();
        sw.stop();

        expect(inRadius.length, equals(250));
        expect(sw.elapsedMilliseconds, lessThan(100));

        // 3. Kiểm chứng ImageCompressHelper xử lý an toàn (không crash khi chạy ngoài nền tảng mobile native)
        final tempDir = Directory.systemTemp.createTempSync('paw_sos_tc21_');
        try {
          final sampleFile = File('${tempDir.path}/sample.jpg')
            ..writeAsBytesSync(List<int>.filled(4096, 0xFF));
          final output = await ImageCompressHelper.compressImage(sampleFile);
          expect(output, isNotNull);
          expect(await output!.length(), lessThan(1024 * 1024));
        } finally {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        }

        await settingsBloc.close();
      },
    );

    testWidgets(
      'TC-22: Tra cứu Phòng khám Thú y Overpass API, lưu ngoại tuyến & Định vị 4 tầng trong phòng kín (UC15, NFR-03)',
      (tester) async {
        // 1. Kiểm chứng LocationService 4 tầng không treo trong phòng kín
        final fakeGeo = _FakeGeolocatorPlatform();
        GeolocatorPlatform.instance = fakeGeo;

        // GPS tắt
        fakeGeo.serviceEnabled = false;
        final disabledRes = await LocationService.instance.getCurrentLocation(forceRefresh: true);
        expect(disabledRes.status, equals(LocationStatus.serviceDisabled));

        // Bị từ chối quyền
        fakeGeo.serviceEnabled = true;
        fakeGeo.permission = LocationPermission.denied;
        fakeGeo.requestPermissionResult = LocationPermission.denied;
        final deniedRes = await LocationService.instance.getCurrentLocation(forceRefresh: true);
        expect(deniedRes.status, equals(LocationStatus.permissionDenied));

        // Tầng 0 onQuickPosition + Tầng 1 live fix thành công
        fakeGeo.permission = LocationPermission.whileInUse;
        fakeGeo.lastKnownPosition =
            _makePos(10.7700, 106.7000, ts: DateTime.now().subtract(const Duration(seconds: 10)));
        fakeGeo.currentPosition = _makePos(10.7769, 106.7009);
        Position? quickPos;
        final liveRes = await LocationService.instance.getCurrentLocation(
          forceRefresh: true,
          onQuickPosition: (p) => quickPos = p,
        );
        expect(quickPos?.latitude, equals(10.7700));
        expect(liveRes.isSuccess, isTrue);
        expect(liveRes.isFromCache, isFalse);

        // Tầng 0 RAM cache < 30 giây phản hồi tức thời (0 lần gọi GPS)
        fakeGeo.getCurrentPositionCalls = 0;
        fakeGeo.currentPositionThrows = true;
        final cacheRes = await LocationService.instance.getCurrentLocation(
          forceRefresh: false,
          highAccuracy: false,
        );
        expect(cacheRes.isSuccess, isTrue);
        expect(cacheRes.isFromCache, isTrue);
        expect(fakeGeo.getCurrentPositionCalls, equals(0));

        // Tầng 3 fallback LastKnown khi định vị trong phòng kín timeout (không treo)
        final sw = Stopwatch()..start();
        final indoorRes = await LocationService.instance.getCurrentLocation(
          forceRefresh: true,
          highAccuracy: true,
        );
        sw.stop();
        expect(indoorRes.isSuccess, isTrue);
        expect(indoorRes.isFromCache, isTrue);
        expect(sw.elapsedMilliseconds, lessThan(2000));

        // 2. Kiểm chứng VetClinicModel phân tích opening_hours & tuần tự hóa JSON ngoại tuyến
        expect(VetClinicModel.evaluateOpenNow('24/7'), isTrue);
        expect(VetClinicModel.evaluateOpenNow('Mo-Su 24/7'), isTrue);
        expect(VetClinicModel.evaluateOpenNow('00:00-23:59'), isTrue);
        expect(VetClinicModel.evaluateOpenNow(''), isNull);

        const clinic = VetClinicModel(
          id: 'osm_node_101',
          name: 'Bệnh viện Thú y Sài Gòn 24/7',
          address: '123 Lê Lợi, Q.1, TP.HCM',
          phone: '02838123456',
          lat: 10.775,
          lng: 106.701,
          openingHours: '24/7',
          isOpenNow: true,
          distanceKm: 0.8,
          isCustomSaved: true,
        );
        final roundTrip = VetClinicModel.fromJson(clinic.toJson());
        expect(roundTrip.id, equals(clinic.id));
        expect(roundTrip.isOpenNow, isTrue);
        expect(roundTrip.isCustomSaved, isTrue);

        // 3. Kiểm chứng VetClinicBloc lưu/xóa phòng khám & VetClinicsScreen hiển thị ưu tiên mở cửa 24/7
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        fakeGeo.currentPositionThrows = false;
        final vetRepo = _InMemoryVetRepo(const [clinic]);
        final vetBloc = VetClinicBloc(repository: vetRepo);

        vetBloc.add(const ToggleSaveVetClinicEvent(clinic));
        await tester.pump(const Duration(milliseconds: 50));
        expect(vetBloc.state.isSaved('osm_node_101'), isTrue);

        vetBloc.add(const ToggleOpenOnlyFilterEvent());
        await tester.pump(const Duration(milliseconds: 50));
        expect(vetBloc.state.onlyOpenNow, isTrue);

        await tester.pumpWidget(
          BlocProvider(
            create: (_) => vetBloc,
            child: const MaterialApp(home: VetClinicsScreen()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Trạm Thú Y Gần Đây'), findsOneWidget);
        expect(find.text('Chỉ hiện đang mở / 24/7'), findsOneWidget);
        expect(find.text('Bệnh viện Thú y Sài Gòn 24/7'), findsOneWidget);
      },
    );
  });
}
