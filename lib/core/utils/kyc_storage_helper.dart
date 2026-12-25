import 'package:supabase_flutter/supabase_flutter.dart';

/// Helper quản lý ảnh tài liệu định danh eKYC trên bucket private `kyc_documents`.
/// Hỗ trợ cả đường dẫn mới (`kyc_documents/<uid>/<file>`) lẫn URL public cũ để tương thích ngược.
class KycStorageHelper {
  KycStorageHelper._();

  static const String kycBucket = 'kyc_documents';
  static const int defaultSignedUrlTtlSeconds = 3600;

  /// Tạo định danh lưu trong DB cho ảnh nằm trong bucket private `kyc_documents`.
  static String buildStorageReference(String objectPath) {
    final cleaned = objectPath.startsWith('/') ? objectPath.substring(1) : objectPath;
    return '$kycBucket/$cleaned';
  }

  /// Trích xuất đường dẫn đối tượng bên trong bucket `kyc_documents` (nếu thuộc bucket này).
  /// Trả `null` nếu URL thuộc bucket khác (VD: fallback `report_images`) hoặc rỗng.
  static String? extractPrivateObjectPath(String? rawUrlOrPath) {
    if (rawUrlOrPath == null) return null;
    final trimmed = rawUrlOrPath.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('$kycBucket/')) {
      return trimmed.substring(kycBucket.length + 1);
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      for (final marker in [
        '/storage/v1/object/public/$kycBucket/',
        '/storage/v1/object/authenticated/$kycBucket/',
        '/storage/v1/object/sign/$kycBucket/',
      ]) {
        final idx = uri.path.indexOf(marker);
        if (idx != -1) {
          final extracted = Uri.decodeComponent(uri.path.substring(idx + marker.length));
          if (extracted.isNotEmpty) return extracted;
        }
      }
    }

    return null;
  }

  /// Chuyển đổi tham chiếu/URL tài liệu KYC thành Signed URL có thời hạn.
  /// Giữ nguyên URL gốc nếu ảnh nằm ngoài bucket private `kyc_documents`.
  static Future<String> resolveSignedUrl(
    SupabaseClient client,
    String? rawUrlOrPath, {
    int expiresInSeconds = defaultSignedUrlTtlSeconds,
  }) async {
    final trimmed = rawUrlOrPath?.trim() ?? '';
    if (trimmed.isEmpty) return '';

    final objectPath = extractPrivateObjectPath(trimmed);
    if (objectPath == null) return trimmed;

    try {
      return await client.storage
          .from(kycBucket)
          .createSignedUrl(objectPath, expiresInSeconds);
    } catch (_) {
      return trimmed;
    }
  }
}
