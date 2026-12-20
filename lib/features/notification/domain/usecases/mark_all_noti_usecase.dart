import 'package:paw_sos/features/notification/domain/repositories/noti_repository.dart';

class MarkAllNotificationsReadUseCase {
  final NotificationRepository repository;
  const MarkAllNotificationsReadUseCase(this.repository);

  Future<void> call() => repository.markAllAsRead();
}
