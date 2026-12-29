enum AppFlavor { user, admin }

/// Cấu hình ứng dụng hỗ trợ tiêm biến môi trường qua `--dart-define` cho bản Production:
/// - `--dart-define=SUPABASE_URL=...`
/// - `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`
/// - `--dart-define=PAWS_DEMO_MODE=false`
///
/// Đồng thời hỗ trợ đồng bộ runtime cờ `demo_mode_enabled` từ bảng `system_settings`
/// do Quản trị viên bật/tắt trực tiếp trên Admin App (không cần biên dịch lại ứng dụng).
class AppConfig {
  static AppFlavor flavor = AppFlavor.user;

  static bool get isAdminApp => flavor == AppFlavor.admin;
  static bool get isUserApp => flavor == AppFlavor.user;

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://vtwqngkmizyqadmcmbmo.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_YpSYI-WhDMhyH9BVOIV_Hw_epowOCjy',
  );

  // Mặc định false (chuẩn production: 1 tuần = 7 ngày).
  // Có thể bật qua `--dart-define=PAWS_DEMO_MODE=true` hoặc bật trực tiếp `demo_mode_enabled`
  // trên tab Hệ thống của Paws SOS Admin App.
  static const bool isDemoMode = bool.fromEnvironment(
    'PAWS_DEMO_MODE',
    defaultValue: false,
  );

  static bool? _serverDemoModeOverride;

  static bool get effectiveDemoMode => _serverDemoModeOverride ?? isDemoMode;

  static void setServerDemoMode(bool? enabled) {
    _serverDemoModeOverride = enabled;
  }

  static Duration get trackingStageDuration {
    if (effectiveDemoMode) {
      return const Duration(minutes: 2);
    }
    return const Duration(days: 7);
  }
}