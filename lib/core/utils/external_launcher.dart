import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Tiện ích mở liên kết ngoài chuẩn SOLID (SRP), hoạt động ổn định trên cả Android 11+ và Windows.
/// Dùng chuỗi fallback 4 tầng: externalApplication -> Android geo/native -> platformDefault/inAppBrowserView -> Windows Shell.
class ExternalLauncher {
  const ExternalLauncher._();

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get _isWindows => !kIsWeb && Platform.isWindows;

  /// Mở một URI bằng ứng dụng ngoài (Chrome, Google Maps, Zalo...), có fallback đầy đủ cho Android & Windows.
  static Future<bool> openUri(Uri uri, {Uri? androidFallbackUri}) async {
    // Tầng 1: Mở thẳng bằng ứng dụng ngoài mặc định (Google Maps / Chrome / Edge)
    try {
      final openedExternal = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (openedExternal) return true;
    } catch (e) {
      debugPrint('ExternalLauncher externalApplication failed for $uri: $e');
    }

    // Tầng 2: Fallback sang Android native intent (VD: geo:lat,lng) nếu được cung cấp
    if (_isAndroid && androidFallbackUri != null) {
      try {
        final openedGeo = await launchUrl(
          androidFallbackUri,
          mode: LaunchMode.externalApplication,
        );
        if (openedGeo) return true;
      } catch (e) {
        debugPrint('ExternalLauncher androidFallback failed for $androidFallbackUri: $e');
      }
    }

    // Tầng 3: Fallback platformDefault / Chrome Custom Tab (inAppBrowserView) cho URL http/https
    try {
      final openedDefault = await launchUrl(uri, mode: LaunchMode.platformDefault);
      if (openedDefault) return true;
    } catch (e) {
      debugPrint('ExternalLauncher platformDefault failed for $uri: $e');
    }

    if (uri.scheme == 'http' || uri.scheme == 'https') {
      try {
        final openedInApp = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
        if (openedInApp) return true;
      } catch (e) {
        debugPrint('ExternalLauncher inAppBrowserView failed for $uri: $e');
      }
    }

    // Tầng 4: Fallback trực tiếp Windows Shell (rundll32 không cắt ký tự & trong query string)
    if (_isWindows && (uri.scheme == 'http' || uri.scheme == 'https')) {
      try {
        await Process.start(
          'rundll32',
          ['url.dll,FileProtocolHandler', uri.toString()],
        );
        return true;
      } catch (e) {
        debugPrint('ExternalLauncher Windows rundll32 failed for $uri: $e');
      }
    }

    return false;
  }

  /// Mở Google Search trên trình duyệt mặc định (Chrome/Edge trên cả Android & Windows).
  static Future<bool> openGoogleSearch(String query) {
    final uri = Uri.https('www.google.com', '/search', {'q': query});
    return openUri(uri);
  }

  /// Mở Google Maps tìm kiếm theo chuẩn Universal URL (tương thích Android Maps App & Windows Chrome).
  static Future<bool> openGoogleMapsSearch({
    required String query,
    double? lat,
    double? lng,
  }) {
    final fullQuery = (lat != null && lng != null)
        ? '$query gần ${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}'
        : query;
    final encoded = Uri.encodeQueryComponent(fullQuery);
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded');
    final geoFallback = (lat != null && lng != null)
        ? Uri.parse('geo:${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}?q=$encoded')
        : null;
    return openUri(uri, androidFallbackUri: geoFallback);
  }

  /// Mở Google Maps ghim tại tọa độ cụ thể (giữ nguyên dấu phẩy lat,lng đúng chuẩn Google Maps).
  static Future<bool> openGoogleMapsLocation(double lat, double lng) {
    final latStr = lat.toStringAsFixed(6);
    final lngStr = lng.toStringAsFixed(6);
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$latStr,$lngStr');
    final geoFallback = Uri.parse('geo:$latStr,$lngStr?q=$latStr,$lngStr');
    return openUri(uri, androidFallbackUri: geoFallback);
  }

  /// Mở Google Maps chỉ đường / xem lộ tuyến tới tọa độ đích (hỗ trợ cả origin tùy chọn).
  static Future<bool> openGoogleMapsDirections({
    required double destLat,
    required double destLng,
    double? originLat,
    double? originLng,
    String travelMode = 'two-wheeler',
  }) {
    final dLat = destLat.toStringAsFixed(6);
    final dLng = destLng.toStringAsFixed(6);
    final originParam = (originLat != null && originLng != null)
        ? '&origin=${originLat.toStringAsFixed(6)},${originLng.toStringAsFixed(6)}'
        : '';
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1$originParam&destination=$dLat,$dLng&travelmode=$travelMode',
    );
    final geoFallback = Uri.parse('geo:$dLat,$dLng?q=$dLat,$dLng');
    return openUri(uri, androidFallbackUri: geoFallback);
  }

  /// Mở lộ tuyến Google Maps kèm tự sao chép đường link nếu thiết bị không có trình duyệt/Maps.
  static Future<void> openGoogleMapsDirectionsWithFeedback(
    BuildContext context, {
    required double destLat,
    required double destLng,
    double? originLat,
    double? originLng,
    String travelMode = 'two-wheeler',
  }) async {
    final ok = await openGoogleMapsDirections(
      destLat: destLat,
      destLng: destLng,
      originLat: originLat,
      originLng: originLng,
      travelMode: travelMode,
    );
    if (!ok && context.mounted) {
      final dLat = destLat.toStringAsFixed(6);
      final dLng = destLng.toStringAsFixed(6);
      final fallbackLink = 'https://www.google.com/maps/dir/?api=1&destination=$dLat,$dLng';
      await Clipboard.setData(ClipboardData(text: fallbackLink));
      if (context.mounted) {
        _notify(
          context,
          'Thiết bị chưa mở được Google Maps trực tiếp — đã sao chép link lộ tuyến vào clipboard.',
        );
      }
    }
  }

  /// Mở gọi điện thoại (`tel:`). Nếu thiết bị là Windows/không hỗ trợ dialer -> sao chép SĐT vào clipboard.
  static Future<void> openPhoneCall(BuildContext context, String rawPhone) async {
    final clean = rawPhone.replaceAll(RegExp(r'[\s\-\.\(\)]'), '');
    if (clean.isEmpty) {
      _notify(context, 'Không tìm thấy số điện thoại hợp lệ.');
      return;
    }

    final opened = await openUri(Uri(scheme: 'tel', path: clean));
    if (!opened && context.mounted) {
      await Clipboard.setData(ClipboardData(text: clean));
      if (context.mounted) {
        _notify(
          context,
          'Đã sao chép SĐT $clean (thiết bị chưa cấu hình ứng dụng gọi điện).',
        );
      }
    }
  }

  /// Mở nhắn tin SMS (`sms:`). Nếu trên Windows/không có app SMS -> sao chép SĐT.
  static Future<void> openSms(BuildContext context, String rawPhone) async {
    final clean = rawPhone.replaceAll(RegExp(r'[\s\-\.\(\)]'), '');
    if (clean.isEmpty) {
      _notify(context, 'Không có số điện thoại để nhắn tin.');
      return;
    }

    final opened = await openUri(Uri(scheme: 'sms', path: clean));
    if (!opened && context.mounted) {
      await Clipboard.setData(ClipboardData(text: clean));
      if (context.mounted) {
        _notify(context, 'Đã sao chép SĐT $clean (thiết bị không hỗ trợ ứng dụng SMS).');
      }
    }
  }

  static void _notify(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
