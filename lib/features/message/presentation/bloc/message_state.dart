import 'package:equatable/equatable.dart';
import '../../data/models/message_model.dart';
abstract class ChatState extends Equatable {
  @override
  List<Object?> get props => [];
}

class ChatInitial extends ChatState {}
class ChatLoading extends ChatState {}

class ChatLoaded extends ChatState {
  final List<ChatMessageModel> messages;
  final String? actionError;
  final int errorNonce;

  ChatLoaded(
    this.messages, {
    this.actionError,
    this.errorNonce = 0,
  });

  @override
  List<Object?> get props => [messages, actionError, errorNonce];
}

class ChatError extends ChatState {
  final String message;
  ChatError(this.message);
  @override
  List<Object?> get props => [message];
}