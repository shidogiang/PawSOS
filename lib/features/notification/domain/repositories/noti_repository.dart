import 'package:paw_sos/features/notification/data/models/notification_model.dart';

abstract class NotificationRepository {
  Stream<List<NotificationModel>> streamMyNotifications();
  Future<void> markAsRead(String notificationId);
  Future<void> markAllAsRead();
}