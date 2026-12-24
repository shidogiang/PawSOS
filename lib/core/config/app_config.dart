enum AppFlavor { user, admin }

class AppConfig {
  static AppFlavor flavor = AppFlavor.user;

  static bool get isAdminApp => flavor == AppFlavor.admin;
  static bool get isUserApp => flavor == AppFlavor.user;

  static const String supabaseUrl = 'https://vtwqngkmizyqadmcmbmo.supabase.co';
  static const String supabasePublishableKey =
      'sb_publishable_YpSYI-WhDMhyH9BVOIV_Hw_epowOCjy';

  // 🔴 Bật true khi đi thi/chấm điểm,  false khi release thật
  static const bool isDemoMode = true;

  // (Tuần) = 2 Phút
  // (Tuần) = 7 Ngày
  static Duration get trackingStageDuration {
    if (isDemoMode) {
      return const Duration(minutes: 2);
    }
    return const Duration(days: 7);
  }
}