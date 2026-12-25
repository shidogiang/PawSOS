enum AppFlavor { user, admin }

/// Cấu hình ứng dụng hỗ trợ tiêm biến môi trường qua `--dart-define` cho bản Production:
/// - `--dart-define=SUPABASE_URL=...`
/// - `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`
/// - `--dart-define=PAWS_DEMO_MODE=false`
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

  // Tiêm `--dart-define=PAWS_DEMO_MODE=false` khi phát hành production thật (1 tuần = 7 ngày).
  // Mặc định true phục vụ môi trường kiểm thử/demo KLTN (1 tuần = 2 phút).
  static const bool isDemoMode = bool.fromEnvironment(
    'PAWS_DEMO_MODE',
    defaultValue: true,
  );

  static Duration get trackingStageDuration {
    if (isDemoMode) {
      return const Duration(minutes: 2);
    }
    return const Duration(days: 7);
  }
}