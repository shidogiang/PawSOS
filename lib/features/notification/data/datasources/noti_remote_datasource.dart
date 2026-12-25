import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/features/notification/data/models/notification_model.dart';

abstract class NotificationRemoteDataSource {
  Stream<List<NotificationModel>> streamMyNotifications();
  Future<void> markAsRead(String notificationId);
  Future<void> markAllAsRead();
}

class NotificationRemoteDataSourceImpl implements NotificationRemoteDataSource {
  final SupabaseClient supabaseClient;
  NotificationRemoteDataSourceImpl(this.supabaseClient);

  @override
  Stream<List<NotificationModel>> streamMyNotifications() {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    return supabaseClient
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .map((list) => list.map((json) => NotificationModel.fromJson(json)).toList());
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await supabaseClient
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  @override
  Future<void> markAllAsRead() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return;
    await supabaseClient
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', userId)
        .eq('is_read', false);
  }
}