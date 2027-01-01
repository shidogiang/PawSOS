import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/core/notifications/device_notification_service.dart';
import 'package:paw_sos/core/settings/app_settings_bloc.dart';
import 'package:paw_sos/core/settings/app_settings_repository.dart';
import 'package:paw_sos/core/theme/app_theme.dart';
import 'package:paw_sos/features/adoption/data/datasources/adoption_remote_datasource.dart';
import 'package:paw_sos/features/adoption/data/repositories/adoption_repository_impl.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_activity_stats_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_my_tracking_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/submit_weekly_usecase.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_bloc.dart';
import 'package:paw_sos/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:paw_sos/features/auth/data/repositories/auth_repositories_impl.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/pages/login_screen.dart';
import 'package:paw_sos/features/message/data/datasources/message_remote_datasource.dart';
import 'package:paw_sos/features/message/data/repositories/message_repository_impl.dart';
import 'package:paw_sos/features/message/domain/usecases/send_image_message_usecase.dart';
import 'package:paw_sos/features/message/domain/usecases/send_message_usecase.dart';
import 'package:paw_sos/features/message/domain/usecases/stream_message_usecase.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_bloc.dart';
import 'package:paw_sos/features/message/presentation/pages/chat_screen.dart';
import 'package:paw_sos/features/notification/data/datasources/noti_remote_datasource.dart';
import 'package:paw_sos/features/notification/data/repositories/noti_repository_impl.dart';
import 'package:paw_sos/features/notification/domain/usecases/mark_all_noti_usecase.dart';
import 'package:paw_sos/features/notification/domain/usecases/mark_noti_usecase.dart';
import 'package:paw_sos/features/notification/domain/usecases/stream_usecase.dart';
import 'package:paw_sos/features/notification/presentation/bloc/noti_bloc.dart';
import 'package:paw_sos/features/notification/presentation/pages/notification_screen.dart';
import 'package:paw_sos/features/profile/data/datasources/profile_remote_datasource.dart';
import 'package:paw_sos/features/profile/data/repositories/profile_repository_impl.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_profile_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_trust_history_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_trust_policy_config_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/update_avatar_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/update_profile_info_usecase.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_history_bloc.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/vet_clinic/data/repositories/vet_clinic_repository_impl.dart';
import 'package:paw_sos/features/vet_clinic/presentation/bloc/vet_clinic_bloc.dart';
import 'package:paw_sos/features/report/data/datasources/report_remote_data_source.dart';
import 'package:paw_sos/features/report/data/repositories/report_repository_impl.dart';
import 'package:paw_sos/features/report/domain/usecases/delete_report_usecase.dart';
import 'package:paw_sos/features/report/domain/usecases/stream_report_usecase.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_bloc.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';
import 'package:paw_sos/features/rescue/data/repositories/rescue_repository_impl.dart';
import 'package:paw_sos/features/rescue/domain/usecases/accept_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/cancel_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/complete_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_ongoing_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_radar_reports_usecase.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/screen/start/main_tab_screen.dart';

/// Entrypoint dành riêng cho Paws SOS User App.
/// Build Android APK: `flutter build apk --release --flavor user -t lib/main.dart`
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.flavor = AppFlavor.user;
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SharedPreferencesLocalStorage(
          persistSessionKey: supabasePersistSessionKey,
        ),
      ),
    );
    debugPrint("Supabase initialized successfully (User App)");
  } catch (e) {
    debugPrint("Error initializing Supabase: $e");
  }

  final supabaseClient = Supabase.instance.client;
  final settingsRepository = LocalFileAppSettingsRepository(
    fileName: 'paw_sos_settings.json',
  );
  final authRepository = AuthRepositoryImpl(AuthRemoteDataSourceImpl(supabaseClient));
  final reportRepository = ReportRepositoryImpl(ReportRemoteDataSourceImpl(supabaseClient));
  final rescueRepository = RescueRepositoryImpl(RescueRemoteDataSourceImpl(supabaseClient));
  final adoptionRepository = AdoptionRepositoryImpl(AdoptionRemoteDataSourceImpl(supabaseClient));
  final notificationRepository =
      NotificationRepositoryImpl(NotificationRemoteDataSourceImpl(supabaseClient));
  final chatRepository = ChatRepositoryImpl(ChatRemoteDataSourceImpl(supabaseClient));
  final profileRepository = ProfileRepositoryImpl(ProfileRemoteDataSourceImpl(supabaseClient));

  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              AppSettingsBloc(repository: settingsRepository)..add(const LoadAppSettings()),
        ),
        BlocProvider(create: (_) => AuthBloc(authRepository: authRepository)),
        BlocProvider(create: (_) => ReportBloc(reportRepository: reportRepository)),
        BlocProvider(
          create: (_) => MyReportBloc(
            streamMyReportsUseCase: StreamMyReportsUseCase(reportRepository),
            deleteReportUseCase: DeleteReportUseCase(reportRepository),
          ),
        ),
        BlocProvider(
          create: (_) => RescueBloc(
            getRadarReportsUseCase: GetRadarReportsUseCase(rescueRepository),
            acceptMissionUseCase: AcceptMissionUseCase(rescueRepository),
            checkOngoingMissionUseCase: CheckOngoingMissionUseCase(rescueRepository),
            completeMissionUseCase: CompleteMissionUseCase(rescueRepository),
            cancelMissionUseCase: CancelMissionUseCase(rescueRepository),
          ),
        ),
        BlocProvider(
          create: (_) => AdoptionBloc(
            getMyTrackingsUseCase: GetMyTrackingsUseCase(adoptionRepository),
            submitWeeklyImageUseCase: SubmitWeeklyImageUseCase(adoptionRepository),
            getActivityStatsUseCase: GetActivityStatsUseCase(adoptionRepository),
          ),
        ),
        BlocProvider(
          create: (_) => NotificationBloc(
            streamNotificationsUseCase: StreamNotificationsUseCase(notificationRepository),
            markNotificationReadUseCase: MarkNotificationReadUseCase(notificationRepository),
            markAllNotificationsReadUseCase: MarkAllNotificationsReadUseCase(notificationRepository),
          ),
        ),
        BlocProvider(
          create: (_) => ChatBloc(
            streamMessagesUseCase: StreamMessagesUseCase(chatRepository),
            sendMessageUseCase: SendMessageUseCase(chatRepository),
            sendImageMessageUseCase: SendImageMessageUseCase(chatRepository),
          ),
        ),
        BlocProvider(
          create: (_) => ProfileBloc(
            getProfileUseCase: GetProfileUseCase(profileRepository),
            updateAvatarUseCase: UpdateAvatarUseCase(profileRepository),
            updateProfileInfoUseCase: UpdateProfileInfoUseCase(profileRepository),
          ),
        ),
        BlocProvider(
          create: (_) => TrustHistoryBloc(
            getTrustHistoryUseCase: GetTrustHistoryUseCase(profileRepository),
          ),
        ),
        BlocProvider(
          create: (_) => TrustPolicyBloc(
            getTrustPolicyConfigUseCase: GetTrustPolicyConfigUseCase(profileRepository),
          ),
        ),
        BlocProvider(
          create: (_) => VetClinicBloc(
            repository: VetClinicRepositoryImpl(),
          ),
        ),
      ],
      child: const PawsSOSApp(),
    ),
  );
}

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class PawsSOSApp extends StatefulWidget {
  const PawsSOSApp({super.key});

  @override
  State<PawsSOSApp> createState() => _PawsSOSAppState();
}

class _PawsSOSAppState extends State<PawsSOSApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeviceNotificationService.instance.onNotificationTapped = _handleDeviceNotificationTap;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    DeviceNotificationService.instance
        .setAppInForeground(state == AppLifecycleState.resumed);
  }

  void _handleDeviceNotificationTap(String reportId, String senderName, String type) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;
    if (type.toUpperCase() == 'CHAT' && reportId.isNotEmpty) {
      nav.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            reporterName: senderName,
            reportId: reportId,
          ),
        ),
      );
    } else {
      nav.push(
        MaterialPageRoute(builder: (_) => const NotificationScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppSettingsBloc, AppSettingsState>(
      builder: (context, settings) {
        return MaterialApp(
          navigatorKey: rootNavigatorKey,
          title: 'Paws SOS',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: settings.themeMode,
          home: const _UserSessionGate(),
        );
      },
    );
  }
}

class _UserSessionGate extends StatefulWidget {
  const _UserSessionGate();

  @override
  State<_UserSessionGate> createState() => _UserSessionGateState();
}

class _UserSessionGateState extends State<_UserSessionGate> {
  Widget? _target;

  @override
  void initState() {
    super.initState();
    _resolveStartScreen();
  }

  Future<void> _resolveStartScreen() async {
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    if (session == null) {
      if (mounted) setState(() => _target = const LoginScreen());
      return;
    }

    try {
      final row = await client
          .from('users')
          .select('role, account_status')
          .eq('id', session.user.id)
          .maybeSingle();

      if (row == null || row['account_status'] != 'active' || row['role'] == 'admin') {
        await client.auth.signOut();
        if (mounted) setState(() => _target = const LoginScreen());
        return;
      }

      if (mounted) {
        setState(() {
          _target = const MainTabScreen();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _target = const MainTabScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_target != null) return _target!;
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: AppTheme.seedColor),
      ),
    );
  }
}
