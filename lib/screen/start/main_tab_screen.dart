import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:paw_sos/core/notifications/device_notification_service.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_state.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_bloc.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_event.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_state.dart';
import 'package:paw_sos/screen/start/home_screen.dart';
import 'package:paw_sos/features/profile/presentation/pages/profile_screen.dart';
import 'package:paw_sos/features/rescue/presentation/pages/rescue_map_screen.dart';
import 'package:paw_sos/features/adoption/presentation/pages/activity_history_screen.dart';

class MainTabScreen extends StatefulWidget {
  const MainTabScreen({super.key});

  @override
  State<MainTabScreen> createState() => _MainTabScreenState();
}

class _MainTabScreenState extends State<MainTabScreen> {
  int _currentIndex = 0;
  bool _hasSeededNotifications = false;
  final Set<String> _seenNotificationIds = <String>{};

  @override
  void initState() {
    super.initState();
    // Khởi động lắng nghe thông báo realtime & thông báo đẩy thiết bị ngay khi vào phiên đăng nhập
    context.read<NotificationBloc>().add(StartListeningNotifications());
    _initDevicePush();
  }

  Future<void> _initDevicePush() async {
    await DeviceNotificationService.instance.initialize();
    await DeviceNotificationService.instance
        .startRealtimeChatListener(Supabase.instance.client);
  }

  @override
  void dispose() {
    DeviceNotificationService.instance
        .stopRealtimeChatListener(Supabase.instance.client);
    super.dispose();
  }

  final List<Widget> _screens = [
    const HomeScreen(),
    const RescueMapScreen(isMainTab: true), 
    const ActivityHistoryScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthUnauthenticated) {
              DeviceNotificationService.instance
                  .stopRealtimeChatListener(Supabase.instance.client);
            }
          },
        ),
        BlocListener<NotificationBloc, NotificationState>(
          listener: (context, state) {
            if (state is! NotificationLoaded) return;
            if (!_hasSeededNotifications) {
              _seenNotificationIds.addAll(state.notifications.map((n) => n.id));
              _hasSeededNotifications = true;
              return;
            }
            for (final notif in state.notifications) {
              if (_seenNotificationIds.add(notif.id) && !notif.isRead) {
                DeviceNotificationService.instance.showFromNotificationModel(notif);
              }
            }
          },
        ),
      ],
      child: Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        backgroundColor: Theme.of(context).cardColor,
        indicatorColor: const Color(0xFFF43F5E).withValues(alpha: 0.2),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: Color(0xFFF43F5E)),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.radar_outlined),
            selectedIcon: Icon(Icons.radar, color: Color(0xFFF43F5E)),
            label: 'Radar',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long, color: Color(0xFFF43F5E)),
            label: 'Hoạt động',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: Color(0xFFF43F5E)),
            label: 'Tài khoản',
          ),
        ],
      ),
      ),
    );
  }
}