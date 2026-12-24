import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:paw_sos/core/location/location_service.dart';

class _FakeGeolocatorPlatform extends GeolocatorPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestPermissionResult = LocationPermission.whileInUse;
  Position? lastKnownPosition;
  Position? currentPosition;
  bool currentPositionHangs = false;
  bool currentPositionThrows = false;
  int getCurrentPositionCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => requestPermissionResult;

  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async {
    return lastKnownPosition;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async {
    getCurrentPositionCalls++;
    if (currentPositionThrows) {
      throw TimeoutException('Simulated GPS timeout');
    }
    if (currentPositionHangs) {
      return Completer<Position>().future;
    }
    if (currentPosition != null) return currentPosition!;
    throw Exception('No fix');
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    return const Stream<Position>.empty();
  }
}

Position _makePos(double lat, double lng, {DateTime? ts}) {
  return Position(
    latitude: lat,
    longitude: lng,
    timestamp: ts ?? DateTime.now(),
    accuracy: 12.0,
    altitude: 0.0,
    altitudeAccuracy: 0.0,
    heading: 0.0,
    headingAccuracy: 0.0,
    speed: 0.0,
    speedAccuracy: 0.0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeGeolocatorPlatform fakeGeo;

  setUp(() {
    fakeGeo = _FakeGeolocatorPlatform();
    GeolocatorPlatform.instance = fakeGeo;
  });

  group('TC-22 (NFR-03): LocationService 4 tầng (không treo trong phòng kín)', () {
    test('trả serviceDisabled khi GPS tắt trên thiết bị', () async {
      fakeGeo.serviceEnabled = false;
      final res = await LocationService.instance.getCurrentLocation(forceRefresh: true);
      expect(res.isSuccess, isFalse);
      expect(res.status, equals(LocationStatus.serviceDisabled));
    });

    test('trả permissionDenied / permissionDeniedForever khi bị từ chối quyền', () async {
      fakeGeo.permission = LocationPermission.denied;
      fakeGeo.requestPermissionResult = LocationPermission.denied;
      final res1 = await LocationService.instance.getCurrentLocation(forceRefresh: true);
      expect(res1.status, equals(LocationStatus.permissionDenied));

      fakeGeo.permission = LocationPermission.deniedForever;
      final res2 = await LocationService.instance.getCurrentLocation(forceRefresh: true);
      expect(res2.status, equals(LocationStatus.permissionDeniedForever));
    });

    test('Tầng 0 callback onQuickPosition + Tầng 1 trả vị trí sống thành công', () async {
      final quick = _makePos(10.7700, 106.7000, ts: DateTime.now().subtract(const Duration(seconds: 10)));
      final live = _makePos(10.7769, 106.7009);
      fakeGeo.lastKnownPosition = quick;
      fakeGeo.currentPosition = live;

      Position? receivedQuick;
      final res = await LocationService.instance.getCurrentLocation(
        forceRefresh: true,
        onQuickPosition: (p) => receivedQuick = p,
      );

      expect(receivedQuick?.latitude, equals(10.7700));
      expect(res.isSuccess, isTrue);
      expect(res.isFromCache, isFalse);
      expect(res.position?.latitude, equals(10.7769));
      expect(res.position?.longitude, equals(106.7009));
    });

    test('Tầng 0 dùng RAM cache < 30 giây khi không forceRefresh (phản hồi tức thời)', () async {
      fakeGeo.currentPositionThrows = true; // Không cần gọi GPS mới
      final res = await LocationService.instance.getCurrentLocation(
        forceRefresh: false,
        highAccuracy: false,
      );
      expect(res.isSuccess, isTrue);
      expect(res.isFromCache, isTrue);
      expect(res.position?.latitude, equals(10.7769));
      expect(fakeGeo.getCurrentPositionCalls, equals(0));
    });

    test('Tầng 3 fallback về LastKnown/Cache khi định vị phòng kín thất bại (không treo)', () async {
      fakeGeo.currentPositionThrows = true;
      fakeGeo.lastKnownPosition = _makePos(10.7800, 106.6950);

      final sw = Stopwatch()..start();
      final res = await LocationService.instance.getCurrentLocation(
        forceRefresh: true,
        highAccuracy: true,
      );
      sw.stop();

      expect(res.isSuccess, isTrue);
      expect(res.isFromCache, isTrue);
      expect(res.position, isNotNull);
      // Không treo vô hạn
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });
  });
}
