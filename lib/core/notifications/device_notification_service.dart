import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:paw_sos/features/notification/data/models/notification_model.dart';

/// Dịch vụ thông báo đẩy cục bộ trên thiết bị điện thoại (SRP).
/// - Dùng Native Android NotificationManager (IMPORTANCE_HIGH heads-up banner, rung + chuông)
///   qua MethodChannel — không phụ thuộc Firebase Server Key, an toàn tuyệt đối trên CI.
/// - Lắng nghe Supabase Realtime `rescue_chats` (bảo vệ bởi RLS) & `notifications` với cơ chế
///   chống bắn trùng (deduplication) và tự ẩn khi người dùng đang mở đúng phòng chat đó.
class DeviceNotificationService {
  DeviceNotificationService._();

  static final DeviceNotificationService instance = DeviceNotificationService._();

  static const MethodChannel _channel =
      MethodChannel('com.example.paw_sos/device_notifications');
  static const String chatChannelId = 'paw_sos_chat_channel';
  static const String alertsChannelId = 'paw_sos_alerts_channel';

  bool _isInitialized = false;
  bool _isAppInForeground = true;
  String? _activeChatReportId;

  RealtimeChannel? _chatRealtimeChannel;
  String? _listeningUserId;
  final Map<String, String> _senderNameCache = {};
  final Map<String, DateTime> _recentDedupeKeys = {};

  void Function(String reportId, String senderName, String type)? onNotificationTapped;

  bool get _isAndroidSupported => !kIsWeb && Platform.isAndroid;

  /// Chuẩn hóa nội dung xem trước cho thông báo đẩy tin nhắn (`[IMG]`, `[LOC]`, văn bản).
  static String formatMessagePreview(String rawMessage) {
    final trimmed = rawMessage.trim();
    if (trimmed.isEmpty) return 'Bạn có một tin nhắn mới';
    if (trimmed.startsWith('[IMG]')) return '📷 Đã gửi một hình ảnh';
    if (trimmed.startsWith('[LOC]')) return '📍 Đã chia sẻ vị trí GPS';
    if (trimmed.length > 120) return '${trimmed.substring(0, 117)}...';
    return trimmed;
  }

  /// Quy tắc tránh làm phiền: chỉ ẩn thông báo đẩy khi người dùng ĐANG mở đúng phòng chat
  /// đó VÀ ứng dụng đang ở foreground (`resumed`).
  static bool shouldSuppressForActiveChat({
    required String? reportId,
    required String? activeChatReportId,
    required bool isAppInForeground,
  }) {
    if (!isAppInForeground) return false;
    if (reportId == null || reportId.isEmpty || activeChatReportId == null) {
      return false;
    }
    return reportId == activeChatReportId;
  }

  /// Tạo ID thông báo ổn định theo từng phòng chat để gom nhóm / hủy gọn gàng.
  static int notificationIdForReport(String reportId) =>
      (reportId.hashCode & 0x7FFFFFFF) % 1000000 + 1000;

  void setAppInForeground(bool isForeground) {
    _isAppInForeground = isForeground;
  }

  void setActiveChat(String reportId) {
    _activeChatReportId = reportId;
    cancelChatNotification(reportId);
  }

  void clearActiveChat(String reportId) {
    if (_activeChatReportId == reportId) {
      _activeChatReportId = null;
    }
  }

  Future<void> initialize() async {
    if (!_isAndroidSupported) return;

    if (!_isInitialized) {
      _channel.setMethodCallHandler(_handleNativeCall);
      _isInitialized = true;
    }

    try {
      final initialPayload = await _channel.invokeMethod<dynamic>('initialize');
      if (initialPayload is Map) {
        _dispatchTapPayload(Map<String, dynamic>.from(initialPayload));
      }
    } catch (e) {
      debugPrint('DeviceNotificationService.initialize skipped: $e');
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onNotificationTapped' && call.arguments is Map) {
      _dispatchTapPayload(Map<String, dynamic>.from(call.arguments as Map));
    }
  }

  void _dispatchTapPayload(Map<String, dynamic> payload) {
    final reportId = payload['reportId']?.toString().trim() ?? '';
    final senderName = payload['senderName']?.toString().trim() ?? 'Trao đổi cứu hộ';
    final type = payload['type']?.toString().trim() ?? 'CHAT';
    if (reportId.isNotEmpty) {
      onNotificationTapped?.call(reportId, senderName.isEmpty ? 'Trao đổi cứu hộ' : senderName, type);
    }
  }

  /// Bắt đầu lắng nghe tin nhắn mới trực tiếp từ Supabase Realtime (`rescue_chats`).
  /// Nhờ RLS `Strict_Rescue_Chat_Select`, thiết bị chỉ nhận đúng tin nhắn các ca mình tham gia.
  Future<void> startRealtimeChatListener(SupabaseClient client) async {
    final myUserId = client.auth.currentUser?.id;
    if (myUserId == null) return;
    if (_chatRealtimeChannel != null && _listeningUserId == myUserId) return;

    await stopRealtimeChatListener(client);
    _listeningUserId = myUserId;

    final channel = client.channel('device_push_rescue_chats_$myUserId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'rescue_chats',
          callback: (payload) {
            _handleIncomingChatRecord(client, myUserId, payload.newRecord);
          },
        )
        .subscribe();

    _chatRealtimeChannel = channel;
  }

  Future<void> stopRealtimeChatListener(SupabaseClient client) async {
    final existing = _chatRealtimeChannel;
    _chatRealtimeChannel = null;
    _listeningUserId = null;
    if (existing != null) {
      try {
        await client.removeChannel(existing);
      } catch (_) {}
    }
  }

  Future<void> _handleIncomingChatRecord(
    SupabaseClient client,
    String myUserId,
    Map<String, dynamic> record,
  ) async {
    final senderId = record['sender_id']?.toString();
    final reportId = record['report_id']?.toString();
    final rawMessage = record['message']?.toString() ?? '';

    if (senderId == null || senderId.isEmpty || senderId == myUserId) return;
    if (reportId == null || reportId.isEmpty) return;

    if (shouldSuppressForActiveChat(
      reportId: reportId,
      activeChatReportId: _activeChatReportId,
      isAppInForeground: _isAppInForeground,
    )) {
      return;
    }

    final senderName = await _resolveSenderName(client, senderId);
    final preview = formatMessagePreview(rawMessage);

    await showChatNotification(
      reportId: reportId,
      senderName: senderName,
      messagePreview: preview,
    );
  }

  Future<String> _resolveSenderName(SupabaseClient client, String senderId) async {
    final cached = _senderNameCache[senderId];
    if (cached != null) return cached;

    try {
      final row = await client
          .from('users')
          .select('full_name')
          .eq('id', senderId)
          .maybeSingle();
      final name = row?['full_name']?.toString().trim();
      if (name != null && name.isNotEmpty) {
        _senderNameCache[senderId] = name;
        return name;
      }
    } catch (_) {}
    return 'Tin nhắn cứu hộ mới';
  }

  /// Đẩy thông báo thiết bị từ bản ghi `NotificationModel` mới đến qua Realtime `notifications`.
  Future<void> showFromNotificationModel(NotificationModel notif) async {
    final upperType = notif.type.toUpperCase();
    if (upperType == 'CHAT') {
      final reportId = notif.reportId;
      if (shouldSuppressForActiveChat(
        reportId: reportId,
        activeChatReportId: _activeChatReportId,
        isAppInForeground: _isAppInForeground,
      )) {
        return;
      }
      if (reportId != null && reportId.isNotEmpty) {
        await showChatNotification(
          reportId: reportId,
          senderName: notif.title.replaceFirst('Tin nhắn mới từ ', '').trim(),
          messagePreview: formatMessagePreview(notif.body),
          customTitle: notif.title,
        );
        return;
      }
    }

    await _showNativeNotification(
      id: (notif.id.hashCode & 0x7FFFFFFF) % 1000000 + 2000,
      channelId: alertsChannelId,
      title: notif.title,
      body: notif.body,
      reportId: notif.reportId,
      senderName: notif.title,
      type: upperType,
      dedupeKey: 'noti:${notif.id}',
    );
  }

  /// Hiển thị thông báo đẩy tin nhắn cứu hộ trên thanh thông báo điện thoại.
  Future<void> showChatNotification({
    required String reportId,
    required String senderName,
    required String messagePreview,
    String? customTitle,
  }) async {
    final title = (customTitle != null && customTitle.trim().isNotEmpty)
        ? customTitle.trim()
        : '💬 $senderName';

    await _showNativeNotification(
      id: notificationIdForReport(reportId),
      channelId: chatChannelId,
      title: title,
      body: messagePreview,
      reportId: reportId,
      senderName: senderName,
      type: 'CHAT',
      dedupeKey: 'chat:$reportId:$messagePreview',
    );
  }

  Future<void> cancelChatNotification(String reportId) async {
    if (!_isAndroidSupported) return;
    try {
      await _channel.invokeMethod<void>('cancelNotification', {
        'id': notificationIdForReport(reportId),
      });
    } catch (_) {}
  }

  Future<void> _showNativeNotification({
    required int id,
    required String channelId,
    required String title,
    required String body,
    required String type,
    required String dedupeKey,
    String? reportId,
    String? senderName,
  }) async {
    if (!_isAndroidSupported) return;

    final now = DateTime.now();
    _recentDedupeKeys.removeWhere((_, ts) => now.difference(ts) > const Duration(seconds: 10));
    if (_recentDedupeKeys.containsKey(dedupeKey)) return;
    _recentDedupeKeys[dedupeKey] = now;

    try {
      await _channel.invokeMethod<bool>('showNotification', {
        'id': id,
        'channelId': channelId,
        'title': title,
        'body': body,
        'reportId': reportId,
        'senderName': senderName,
        'type': type,
      });
    } catch (e) {
      debugPrint('DeviceNotificationService.showNotification error: $e');
    }
  }
}
