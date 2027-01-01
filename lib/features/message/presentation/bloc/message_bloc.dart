import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/utils/bloc_transformers.dart';
import '../../domain/usecases/stream_message_usecase.dart';
import '../../domain/usecases/send_message_usecase.dart';
import '../../domain/usecases/send_image_message_usecase.dart';
import '../../data/models/message_model.dart';
import 'message_event.dart';
import 'message_state.dart';

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  final StreamMessagesUseCase streamMessagesUseCase;
  final SendMessageUseCase sendMessageUseCase;
  final SendImageMessageUseCase? sendImageMessageUseCase;

  ChatBloc({
    required this.streamMessagesUseCase,
    required this.sendMessageUseCase,
    this.sendImageMessageUseCase,
  }) : super(ChatInitial()) {
    // Dùng restartable() để tự động hủy stream của ca cũ khi mở ca mới
    on<StartListeningChat>(
      (event, emit) async {
        emit(ChatLoading());
        await emit.forEach<List<ChatMessageModel>>(
          streamMessagesUseCase.call(event.reportId),
          onData: (messages) => ChatLoaded(messages),
          onError: (error, stackTrace) => ChatError("Lỗi tải tin nhắn"),
        );
      },
      transformer: restartable(),
    );

    on<SendMessageEvent>((event, emit) async {
      try {
        await sendMessageUseCase.call(event.reportId, event.message);
      } catch (e) {
        debugPrint('Lỗi gửi tin nhắn: $e');
        final current = state;
        final clean = e.toString().replaceAll('Exception: ', '').trim();
        if (current is ChatLoaded) {
          emit(
            ChatLoaded(
              current.messages,
              actionError: 'Không thể gửi tin nhắn: $clean',
              errorNonce: current.errorNonce + 1,
            ),
          );
        }
      }
    });

    on<SendImageMessageEvent>((event, emit) async {
      try {
        final useCase = sendImageMessageUseCase;
        if (useCase == null) return;
        await useCase.call(event.reportId, event.imageFile);
      } catch (e) {
        debugPrint('Lỗi gửi ảnh chat: $e');
        final current = state;
        final clean = e.toString().replaceAll('Exception: ', '').trim();
        if (current is ChatLoaded) {
          emit(
            ChatLoaded(
              current.messages,
              actionError: 'Không thể gửi ảnh: $clean',
              errorNonce: current.errorNonce + 1,
            ),
          );
        }
      }
    });
  }
}