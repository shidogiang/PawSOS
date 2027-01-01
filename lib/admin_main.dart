import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/core/settings/app_settings_bloc.dart';
import 'package:paw_sos/core/settings/app_settings_repository.dart';
import 'package:paw_sos/core/theme/app_theme.dart';
import 'package:paw_sos/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:paw_sos/features/admin/presentation/bloc/admin_bloc.dart';
import 'package:paw_sos/features/admin/presentation/pages/admin_auth_screen.dart';
import 'package:paw_sos/features/admin/presentation/pages/admin_main_screen.dart';
import 'package:paw_sos/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:paw_sos/features/auth/data/repositories/auth_repositories_impl.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';

/// Entrypoint dành riêng cho Paws SOS Admin App.
/// - Chạy thử Android: `flutter run --flavor admin -t lib/admin_main.dart`
/// - Build Android APK: `flutter build apk --release --flavor admin -t lib/admin_main.dart`
/// - Build Windows: `flutter build windows --release -t lib/admin_main.dart`
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.flavor = AppFlavor.admin;
  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SharedPreferencesLocalStorage(
          persistSessionKey: 'PAWS_SOS_ADMIN_SESSION_KEY',
        ),
      ),
    );
    debugPrint("Supabase initialized successfully (Admin App)");
  } catch (e) {
    debugPrint("Error initializing Supabase: $e");
  }

  final supabaseClient = Supabase.instance.client;
  final settingsRepository = LocalFileAppSettingsRepository(
    fileName: 'paw_sos_admin_settings.json',
  );
  final authRepository = AuthRepositoryImpl(AuthRemoteDataSourceImpl(supabaseClient));
  final adminRemoteDataSource = AdminRemoteDataSourceImpl(supabaseClient);

  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              AppSettingsBloc(repository: settingsRepository)..add(const LoadAppSettings()),
        ),
        BlocProvider(create: (_) => AuthBloc(authRepository: authRepository)),
        BlocProvider(create: (_) => AdminBloc(remoteDataSource: adminRemoteDataSource)),
      ],
      child: const PawsSOSAdminApp(),
    ),
  );
}

class PawsSOSAdminApp extends StatelessWidget {
  const PawsSOSAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppSettingsBloc, AppSettingsState>(
      builder: (context, settings) {
        return MaterialApp(
          title: 'Paws SOS Admin',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: settings.themeMode,
          home: const _AdminSessionGate(),
        );
      },
    );
  }
}

class _AdminSessionGate extends StatefulWidget {
  const _AdminSessionGate();

  @override
  State<_AdminSessionGate> createState() => _AdminSessionGateState();
}

class _AdminSessionGateState extends State<_AdminSessionGate> {
  Widget? _target;

  @override
  void initState() {
    super.initState();
    _resolveAdminSession();
  }

  Future<void> _resolveAdminSession() async {
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    if (session == null) {
      if (mounted) setState(() => _target = const AdminLoginScreen());
      return;
    }

    try {
      // Kiểm tra chặt chẽ (Fail-Closed, đồng nhất với OBS-04):
      // bắt buộc RPC is_admin() == true VÀ hồ sơ users có role == 'admin', account_status == 'active'.
      bool rpcIsAdmin = false;
      try {
        rpcIsAdmin = (await client.rpc('is_admin')) == true;
      } catch (_) {
        rpcIsAdmin = false;
      }

      final row = await client
          .from('users')
          .select('role, account_status')
          .eq('id', session.user.id)
          .maybeSingle();

      final isValidAdmin = rpcIsAdmin &&
          row != null &&
          row['role'] == 'admin' &&
          row['account_status'] == 'active';

      if (!isValidAdmin) {
        await client.auth.signOut();
        if (mounted) setState(() => _target = const AdminLoginScreen());
        return;
      }

      if (mounted) setState(() => _target = const AdminMainScreen());
    } catch (_) {
      if (mounted) setState(() => _target = const AdminLoginScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_target != null) return _target!;
    return const Scaffold(
      backgroundColor: Color(0xFF0F172A),
      body: Center(
        child: CircularProgressIndicator(color: AppTheme.seedColor),
      ),
    );
  }
}
