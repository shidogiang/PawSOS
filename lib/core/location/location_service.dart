import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationStatus {
  success,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  failed,
}

class LocationResult {
  final LocationStatus status;
  final Position? position;
  final bool isFromCache;
  final String? errorMessage;

  const LocationResult._({
    required this.status,
    this.position,
    this.isFromCache = false,
    this.errorMessage,
  });

  bool get isSuccess => status == LocationStatus.success && position != null;

  factory LocationResult.success(Position position, {bool isFromCache = false}) {
    return LocationResult._(
      status: LocationStatus.success,
      position: position,
      isFromCache: isFromCache,
    );
  }

  factory LocationResult.error(LocationStatus status, String message) {
    return LocationResult._(
      status: status,
      errorMessage: message,
    );
  }
}

/// Dịch vụ định vị tập trung (SRP) tối ưu cho Android (trong nhà & ngoài trời):
/// 1. Trả nhanh vị trí gần nhất (RAM cache / LastKnown từ Fused + LocationManager) qua [onQuickPosition].
/// 2. Lấy vị trí sống theo chiến lược đa tầng có timeout ngắn, không bao giờ treo vô hạn.
/// 3. Tự động fallback sang Wi-Fi/Cell & Android LocationManager gốc (khắc phục lỗi treo GMS trên Android).
class LocationService {
  LocationService._();

  static final LocationService instance = LocationService._();

  Position? _cachedPosition;
  DateTime? _cachedAt;

  Position? get lastKnownMemoryPosition => _cachedPosition;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  Future<LocationResult> getCurrentLocation({
    bool highAccuracy = false,
    bool forceRefresh = false,
    void Function(Position position)? onQuickPosition,
  }) async {
    // 1. Kiểm tra dịch vụ vị trí trên máy
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationResult.error(
        LocationStatus.serviceDisabled,
        'Vui lòng bật GPS (Vị trí) trên điện thoại.',
      );
    }

    // 2. Kiểm tra & xin quyền vị trí
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return LocationResult.error(
          LocationStatus.permissionDenied,
          'Ứng dụng cần quyền truy cập Vị trí để định vị.',
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return LocationResult.error(
        LocationStatus.permissionDeniedForever,
        'Quyền Vị trí bị chặn vĩnh viễn. Vui lòng mở Cài đặt để cấp quyền.',
      );
    }

    // 3. Tầng 0: Lấy nhanh tọa độ Cache / LastKnown (< 100ms) để UI hiển thị tức thì
    final quickPos = await _getBestLastKnownPosition();
    if (quickPos != null) {
      onQuickPosition?.call(quickPos);

      // Nếu không cần làm mới ép buộc & cache RAM còn mới (< 30 giây) -> trả ngay cho mượt
      final cachedAt = _cachedAt;
      if (!forceRefresh &&
          !highAccuracy &&
          _cachedPosition != null &&
          cachedAt != null &&
          DateTime.now().difference(cachedAt) < const Duration(seconds: 30)) {
        return LocationResult.success(_cachedPosition!, isFromCache: true);
      }
    }

    // 4. Tầng 1: Định vị nhanh bằng FusedLocationProvider (ưu tiên tốc độ & độ chính xác)
    final primaryAccuracy = highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium;
    Position? livePos = await _trySingleFix(
      accuracy: primaryAccuracy,
      forceLocationManager: false,
      timeout: Duration(seconds: highAccuracy ? 4 : 3),
    );

    // 5. Tầng 2 (Fallback Android trong nhà / GMS bị treo):
    // Đua song song giữa Fused (Wi-Fi/Cell) và Android LocationManager gốc (Stream kích hoạt nhanh)
    if (livePos == null) {
      if (_isAndroid) {
        final raceFutures = <Future<Position>>[
          _singleStreamFix(
            _buildSettings(
              accuracy: LocationAccuracy.medium,
              forceLocationManager: true,
            ),
            const Duration(seconds: 4),
          ),
          _singleStreamFix(
            _buildSettings(
              accuracy: LocationAccuracy.low,
              forceLocationManager: false,
            ),
            const Duration(seconds: 3),
          ),
        ];
        livePos = await _firstValidPosition(raceFutures);
      } else {
        livePos = await _trySingleFix(
          accuracy: LocationAccuracy.low,
          forceLocationManager: false,
          timeout: const Duration(seconds: 3),
        );
      }
    }

    // 6. Tầng 3: Nếu vẫn chưa lấy được fix mới -> dùng lại tọa độ LastKnown/Cache
    if (livePos != null) {
      _saveCache(livePos);
      return LocationResult.success(livePos);
    }

    final fallbackPos = quickPos ?? await _getBestLastKnownPosition();
    if (fallbackPos != null) {
      _saveCache(fallbackPos);
      return LocationResult.success(fallbackPos, isFromCache: true);
    }

    return LocationResult.error(
      LocationStatus.failed,
      'Không thể lấy vị trí lúc này. Hãy bật "Độ chính xác vị trí của Google" hoặc di chuyển ra gần cửa sổ.',
    );
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  void _saveCache(Position pos) {
    _cachedPosition = pos;
    _cachedAt = DateTime.now();
  }

  LocationSettings _buildSettings({
    required LocationAccuracy accuracy,
    bool forceLocationManager = false,
    Duration? timeLimit,
  }) {
    if (_isAndroid) {
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: 0,
        forceLocationManager: forceLocationManager,
        intervalDuration: const Duration(milliseconds: 500),
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(
      accuracy: accuracy,
      distanceFilter: 0,
      timeLimit: timeLimit,
    );
  }

  Future<Position?> _trySingleFix({
    required LocationAccuracy accuracy,
    required bool forceLocationManager,
    required Duration timeout,
  }) async {
    try {
      final settings = _buildSettings(
        accuracy: accuracy,
        forceLocationManager: forceLocationManager,
        timeLimit: timeout,
      );
      return await Geolocator.getCurrentPosition(locationSettings: settings)
          .timeout(timeout + const Duration(milliseconds: 500));
    } catch (_) {
      return null;
    }
  }

  /// Lấy fix đầu tiên qua Stream và HỦY subscription ngay lập tức khi có kết quả hoặc hết timeout.
  Future<Position> _singleStreamFix(LocationSettings settings, Duration timeout) {
    final completer = Completer<Position>();
    StreamSubscription<Position>? sub;
    Timer? timer;

    timer = Timer(timeout, () {
      sub?.cancel();
      if (!completer.isCompleted) {
        completer.completeError(TimeoutException('Location stream timeout'));
      }
    });

    sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) {
        timer?.cancel();
        sub?.cancel();
        if (!completer.isCompleted) {
          completer.complete(pos);
        }
      },
      onError: (Object err) {
        timer?.cancel();
        sub?.cancel();
        if (!completer.isCompleted) {
          completer.completeError(err);
        }
      },
      cancelOnError: true,
    );

    return completer.future;
  }

  Future<Position?> _firstValidPosition(List<Future<Position>> futures) async {
    if (futures.isEmpty) return null;
    final completer = Completer<Position?>();
    var remaining = futures.length;

    for (final future in futures) {
      future.then((pos) {
        if (!completer.isCompleted) {
          completer.complete(pos);
        }
      }).catchError((_) {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      });
    }
    return completer.future;
  }

  Future<Position?> _getBestLastKnownPosition() async {
    final candidates = <Position>[];

    if (_cachedPosition != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < const Duration(minutes: 10)) {
      candidates.add(_cachedPosition!);
    }

    try {
      final fusedLast = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: false,
      ).timeout(const Duration(seconds: 1));
      if (fusedLast != null) candidates.add(fusedLast);
    } catch (_) {}

    if (_isAndroid) {
      try {
        final nativeLast = await Geolocator.getLastKnownPosition(
          forceAndroidLocationManager: true,
        ).timeout(const Duration(seconds: 1));
        if (nativeLast != null) candidates.add(nativeLast);
      } catch (_) {}
    }

    if (candidates.isEmpty) return null;

    candidates.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return candidates.first;
  }
}
