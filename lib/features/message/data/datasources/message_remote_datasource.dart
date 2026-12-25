import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message_model.dart';

abstract class ChatRemoteDataSource {
  Stream<List<ChatMessageModel>> streamMessages(String reportId);
  Future<void> sendMessage(String reportId, String message);
  Future<void> sendImageMessage(String reportId, File imageFile);
}

class ChatRemoteDataSourceImpl implements ChatRemoteDataSource {
  final SupabaseClient supabaseClient;

  ChatRemoteDataSourceImpl(this.supabaseClient);

  @override
  Stream<List<ChatMessageModel>> streamMessages(String reportId) {
    //  Lấy tin nhắn Real-time, sắp xếp mới nhất xếp trước 
    return supabaseClient
        .from('rescue_chats')
        .stream(primaryKey: ['id'])
        .eq('report_id', reportId)
        .order('created_at', ascending: false) 
        .map((list) => list.map((json) => ChatMessageModel.fromJson(json)).toList());
  }

  @override
  Future<void> sendMessage(String reportId, String message) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) throw Exception("Chưa đăng nhập!");

    await supabaseClient.from('rescue_chats').insert({
      'report_id': reportId,
      'sender_id': userId,
      'message': message,
    });
  }

  @override
  Future<void> sendImageMessage(String reportId, File imageFile) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) throw Exception("Chưa đăng nhập!");

    final ext = imageFile.path.split('.').last;
    final path = 'chat/$reportId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await supabaseClient.storage.from('report_images').upload(path, imageFile);
    final publicUrl = supabaseClient.storage.from('report_images').getPublicUrl(path);

    await sendMessage(reportId, '[IMG]$publicUrl');
  }
}