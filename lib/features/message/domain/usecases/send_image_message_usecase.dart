import 'dart:io';
import '../repositories/message_repository.dart';

class SendImageMessageUseCase {
  final ChatRepository repository;

  const SendImageMessageUseCase(this.repository);

  Future<void> call(String reportId, File imageFile) =>
      repository.sendImageMessage(reportId, imageFile);
}
