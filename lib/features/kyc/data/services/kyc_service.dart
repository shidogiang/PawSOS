import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/core/utils/kyc_storage_helper.dart';
import 'package:paw_sos/core/utils/security_helpers.dart';

class KycStatusSnapshot {
  final String phoneNumber;
  final String kycStatus;
  final bool isVerified;
  final Map<String, dynamic>? latestRequest;

  const KycStatusSnapshot({
    required this.phoneNumber,
    required this.kycStatus,
    required this.isVerified,
    this.latestRequest,
  });
}

/// Dịch vụ tầng Data xử lý luồng eKYC (tải trạng thái, tạo Signed URL, tải ảnh lên bucket riêng tư
/// `kyc_documents`, băm SHA-256 CCCD và gọi RPC `submit_kyc_request`), tách biệt hoàn toàn khỏi UI.
class KycService {
  final SupabaseClient _client;

  KycService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  Future<KycStatusSnapshot?> loadCurrentStatus() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    final userRow = await _client
        .from('users')
        .select('phone_number, kyc_status, is_kyc_verified')
        .eq('id', user.id)
        .maybeSingle();

    final reqRows = await _client
        .from('kyc_requests')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(1);

    Map<String, dynamic>? latestRequest;
    if ((reqRows as List).isNotEmpty) {
      final rawReq = Map<String, dynamic>.from(reqRows.first as Map);
      final signedUrls = await Future.wait([
        KycStorageHelper.resolveSignedUrl(_client, rawReq['front_id_image_url']?.toString()),
        KycStorageHelper.resolveSignedUrl(_client, rawReq['back_id_image_url']?.toString()),
        KycStorageHelper.resolveSignedUrl(_client, rawReq['selfie_image_url']?.toString()),
      ]);
      rawReq['front_id_image_url'] = signedUrls[0];
      rawReq['back_id_image_url'] = signedUrls[1];
      rawReq['selfie_image_url'] = signedUrls[2];
      latestRequest = rawReq;
    }

    final isVerified = userRow?['is_kyc_verified'] == true;
    var status = userRow?['kyc_status']?.toString() ?? 'unverified';
    if (!isVerified && latestRequest?['status'] == 'pending') {
      status = 'pending';
    }

    return KycStatusSnapshot(
      phoneNumber: userRow?['phone_number']?.toString() ??
          user.userMetadata?['phone']?.toString() ??
          '',
      kycStatus: status,
      isVerified: isVerified,
      latestRequest: latestRequest,
    );
  }

  Future<String> _uploadKycImage(File file, String userId, String label) async {
    final ext = file.path.split('.').last;
    final path = '$userId/${DateTime.now().millisecondsSinceEpoch}_$label.$ext';
    await _client.storage.from(KycStorageHelper.kycBucket).upload(path, file);
    return KycStorageHelper.buildStorageReference(path);
  }

  Future<void> submitKycRequest({
    required String cccdNumber,
    required File frontFile,
    required File backFile,
    required File selfieFile,
    required String phoneNumber,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('Vui lòng đăng nhập lại trước khi nộp KYC.');
    }

    final cccdHash = PureDartSha256.hash(cccdNumber.trim());
    final urls = await Future.wait([
      _uploadKycImage(frontFile, userId, 'front'),
      _uploadKycImage(backFile, userId, 'back'),
      _uploadKycImage(selfieFile, userId, 'selfie'),
    ]);

    final phone = phoneNumber.isNotEmpty ? phoneNumber : '+84000000000';
    await _client.rpc('submit_kyc_request', params: {
      'p_id_card_number_hash': cccdHash,
      'p_front_id_image_url': urls[0],
      'p_back_id_image_url': urls[1],
      'p_selfie_image_url': urls[2],
      'p_submitted_phone': phone,
    });
  }
}
