
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/bloc_transformers.dart';
import 'package:paw_sos/features/notification/domain/usecases/mark_all_noti_usecase.dart';
import 'package:paw_sos/features/notification/domain/usecases/mark_noti_usecase.dart';
import 'package:paw_sos/features/notification/domain/usecases/stream_usecase.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_event.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_state.dart';
import 'package:paw_sos/features/notification/data/models/notification_model.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  final StreamNotificationsUseCase streamNotificationsUseCase;
  final MarkNotificationReadUseCase markNotificationReadUseCase;
  final MarkAllNotificationsReadUseCase? markAllNotificationsReadUseCase;

  NotificationBloc({
    required this.streamNotificationsUseCase,
    required this.markNotificationReadUseCase,
    this.markAllNotificationsReadUseCase,
  }) : super(NotificationInitial()) {
    on<StartListeningNotifications>(
      (event, emit) async {
        emit(NotificationLoading());

        await emit.forEach<List<NotificationModel>>(
          streamNotificationsUseCase.call(),
          onData: (notifications) => NotificationLoaded(notifications),
          onError: (error, stackTrace) => NotificationError("Lỗi tải thông báo"),
        );
      },
      transformer: restartable(),
    );

    on<MarkAsReadEvent>((event, emit) async {
      try {
        await markNotificationReadUseCase.call(event.notificationId);
      } catch (e) {
        debugPrint('NotificationBloc.MarkAsReadEvent error: $e');
      }
    });

    on<MarkAllAsReadEvent>((event, emit) async {
      try {
        await markAllNotificationsReadUseCase?.call();
      } catch (e) {
        debugPrint('NotificationBloc.MarkAllAsReadEvent error: $e');
      }
    });
  }
}