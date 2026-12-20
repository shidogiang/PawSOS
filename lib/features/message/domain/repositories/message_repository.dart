import 'dart:io';
import '../../data/models/MessageModel.dart';

abstract class ChatRepository {
  Stream<List<ChatMessageModel>> streamMessages(String reportId);
  Future<void> sendMessage(String reportId, String message);
  Future<void> sendImageMessage(String reportId, File imageFile);
}