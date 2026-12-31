import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/adoption/presentation/pages/activity_history_screen.dart';
import 'package:paw_sos/features/message/presentation/pages/chat_screen.dart';
import 'package:paw_sos/features/notification/data/models/notification_model.dart';
import 'package:paw_sos/features/profile/presentation/pages/trust_score_history_screen.dart';
import 'package:paw_sos/screen/start/profile/kyc_screen.dart';
import '../bloc/noti_bloc.dart';
import '../bloc/noti_state.dart';
import '../bloc/noti_event.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  @override
  void initState() {
    super.initState();
    final currentState = context.read<NotificationBloc>().state;
    if (currentState is NotificationInitial || currentState is NotificationError) {
      context.read<NotificationBloc>().add(StartListeningNotifications());
    }
  }

  Future<void> _reloadNotifications() async {
    context.read<NotificationBloc>().add(StartListeningNotifications());
    await Future.delayed(const Duration(milliseconds: 400));
  }

  void _handleNotificationTap(NotificationModel notif) {
    if (!notif.isRead) {
      context.read<NotificationBloc>().add(MarkAsReadEvent(notif.id));
    }

    final upperType = notif.type.toUpperCase();
    if (upperType == 'CHAT' && notif.reportId != null && notif.reportId!.isNotEmpty) {
      final senderLabel = notif.title.replaceFirst('Tin nhắn mới từ ', '').trim();
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            reporterName: senderLabel.isEmpty ? 'Trao đổi cứu hộ' : senderLabel,
            reportId: notif.reportId!,
          ),
        ),
      );
    } else if (upperType == 'KYC') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const KycScreen()));
    } else if (upperType == 'PENALTY') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const TrustScoreHistoryScreen()),
      );
    } else if (upperType == 'RESCUE' || (notif.reportId != null && notif.reportId!.isNotEmpty)) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ActivityHistoryScreen()),
      );
    }
  }

  (IconData, Color) _iconForType(String type) {
    switch (type.toUpperCase()) {
      case 'CHAT':
        return (Icons.chat_bubble_rounded, Colors.blue);
      case 'RESCUE':
        return (Icons.local_hospital, Colors.red);
      case 'PENALTY':
        return (Icons.gavel_rounded, Colors.deepOrange);
      case 'KYC':
        return (Icons.verified_user_outlined, Colors.teal);
      default:
        return (Icons.notifications_active_outlined, Colors.blue);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.cardColor,
        elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Thông báo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        actions: [
          BlocBuilder<NotificationBloc, NotificationState>(
            builder: (context, state) {
              final hasUnread = state is NotificationLoaded &&
                  state.notifications.any((n) => !n.isRead);
              if (!hasUnread) return const SizedBox.shrink();
              return TextButton.icon(
                onPressed: () {
                  context.read<NotificationBloc>().add(MarkAllAsReadEvent());
                },
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('Đọc tất cả', style: TextStyle(fontSize: 12)),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reloadNotifications,
        child: BlocBuilder<NotificationBloc, NotificationState>(
          builder: (context, state) {
            if (state is NotificationLoading) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 140),
                  Center(child: CircularProgressIndicator(color: Color(0xFFF43F5E))),
                ],
              );
            }

            if (state is NotificationError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 120),
                  Center(child: Text(state.message, style: const TextStyle(color: Colors.red))),
                  const SizedBox(height: 12),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: _reloadNotifications,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tải lại'),
                    ),
                  ),
                ],
              );
            }

            if (state is NotificationLoaded) {
              final notifications = state.notifications;

              if (notifications.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    const SizedBox(height: 140),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_off,
                          size: 64,
                          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Chưa có thông báo nào',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              }

              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: notifications.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.15),
                  indent: 70,
                ),
                itemBuilder: (context, index) {
                  final notif = notifications[index];
                  final (iconData, iconColor) = _iconForType(notif.type);

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    tileColor: notif.isRead
                        ? Colors.transparent
                        : theme.colorScheme.primary.withValues(alpha: 0.08),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(iconData, color: iconColor, size: 20),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            notif.title,
                            style: TextStyle(
                              fontWeight: notif.isRead ? FontWeight.w500 : FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (!notif.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          notif.body,
                          style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          notif.timeAgo,
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                    onTap: () => _handleNotificationTap(notif),
                  );
                },
              );
            }

            return ListView(physics: const AlwaysScrollableScrollPhysics());
          },
        ),
      ),
    );
  }
}
