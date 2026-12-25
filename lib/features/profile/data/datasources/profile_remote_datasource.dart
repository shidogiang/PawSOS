import 'dart:io';
import 'package:paw_sos/features/profile/data/models/profile_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class ProfileRemoteDataSource {
  Future<ProfileModel> getProfileData();
  Future<String> uploadAvatar(File imageFile);
  Future<void> updateProfileInfo({required String fullName, String? email});
  Future<List<TrustHistoryModel>> getTrustScoreHistory();
  Future<TrustPolicyConfigModel> getTrustPolicyConfig();
}

class ProfileRemoteDataSourceImpl implements ProfileRemoteDataSource {
  final SupabaseClient supabaseClient;

  ProfileRemoteDataSourceImpl(this.supabaseClient);

  @override
  Future<ProfileModel> getProfileData() async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) throw Exception("Chưa đăng nhập");

    final metadata = user.userMetadata ?? {};
    final fallbackName = metadata['full_name']?.toString() ??
        user.email?.split('@')[0] ??
        'Thành viên Paws SOS';

    final DateTime createdAt = DateTime.parse(user.createdAt);
    final String joinDate = 'Thg ${createdAt.month}, ${createdAt.year}';

    final Future<dynamic> q1 = supabaseClient
        .from('users')
        .select('full_name, phone_number, avatar_url, trust_score, role, kyc_status, is_kyc_verified, account_status, suspended_until')
        .eq('id', user.id)
        .maybeSingle();
    final Future<dynamic> q2 = supabaseClient
        .from('animal_reports')
        .select('id')
        .eq('rescuer_id', user.id)
        .eq('status', 'RESOLVED');
    final Future<dynamic> q3 = supabaseClient
        .from('animal_reports')
        .select('id')
        .eq('reporter_id', user.id);
    final Future<dynamic> q4 = supabaseClient
        .from('adoption_tracking')
        .select('id')
        .eq('adopter_id', user.id);
    final Future<dynamic> q5 = supabaseClient
        .from('kyc_requests')
        .select('status, rejection_reason')
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(1);

    final results = await Future.wait([q1, q2, q3, q4, q5]);

    final userRow = results[0] as Map<String, dynamic>?;
    final rescuedCount = (results[1] as List).length;
    final reportedCount = (results[2] as List).length;
    final adoptedCount = (results[3] as List).length;
    final kycRows = results[4] as List;
    final latestKyc = kycRows.isNotEmpty
        ? Map<String, dynamic>.from(kycRows.first as Map)
        : null;

    final displayName = (userRow?['full_name']?.toString().trim().isNotEmpty == true)
        ? userRow!['full_name'].toString()
        : fallbackName;
    final phoneNumber = userRow?['phone_number']?.toString() ??
        metadata['phone']?.toString() ??
        '';
    final trustScore = (userRow?['trust_score'] as num?)?.toInt() ?? 50;
    final role = userRow?['role']?.toString() ?? 'reporter';
    final kycStatus = userRow?['kyc_status']?.toString() ?? 'unverified';
    final isKycVerified = userRow?['is_kyc_verified'] == true;
    final accountStatus = userRow?['account_status']?.toString() ?? 'active';
    final suspendedUntil = userRow?['suspended_until'] != null
        ? DateTime.tryParse(userRow!['suspended_until'].toString())
        : null;

    return ProfileModel(
      displayName: displayName,
      phoneNumber: phoneNumber,
      avatarUrl: userRow?['avatar_url']?.toString(),
      joinDate: joinDate,
      trustScore: trustScore,
      rescuedCount: rescuedCount,
      reportedCount: reportedCount,
      adoptedCount: adoptedCount,
      role: role,
      kycStatus: kycStatus,
      isKycVerified: isKycVerified,
      accountStatus: accountStatus,
      suspendedUntil: suspendedUntil,
      latestKycRejectionReason:
          (latestKyc != null && latestKyc['status'] == 'rejected')
              ? latestKyc['rejection_reason']?.toString()
              : null,
    );
  }

  @override
  Future<String> uploadAvatar(File imageFile) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) throw Exception('Vui lòng đăng nhập để đổi ảnh đại diện.');

    final ext = imageFile.path.split('.').last;
    final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}_avatar.$ext';

    String publicUrl;
    try {
      await supabaseClient.storage.from('avatars').upload(path, imageFile);
      publicUrl = supabaseClient.storage.from('avatars').getPublicUrl(path);
    } catch (_) {
      final fallbackPath = 'avatars/$path';
      await supabaseClient.storage.from('report_images').upload(fallbackPath, imageFile);
      publicUrl = supabaseClient.storage.from('report_images').getPublicUrl(fallbackPath);
    }

    await supabaseClient
        .from('users')
        .update({'avatar_url': publicUrl})
        .eq('id', user.id);

    return publicUrl;
  }

  @override
  Future<void> updateProfileInfo({required String fullName, String? email}) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) throw Exception('Vui lòng đăng nhập để cập nhật thông tin.');

    final trimmedName = fullName.trim();
    if (trimmedName.length < 2) {
      throw Exception('Họ và tên phải có tối thiểu 2 ký tự.');
    }

    final updates = <String, dynamic>{'full_name': trimmedName};
    final trimmedEmail = email?.trim() ?? '';
    if (trimmedEmail.isNotEmpty) {
      if (!trimmedEmail.contains('@') || !trimmedEmail.contains('.')) {
        throw Exception('Địa chỉ email không hợp lệ.');
      }
      updates['email'] = trimmedEmail.toLowerCase();
    }

    await supabaseClient.from('users').update(updates).eq('id', user.id);

    try {
      await supabaseClient.auth.updateUser(
        UserAttributes(data: {'full_name': trimmedName}),
      );
    } catch (_) {}
  }

  @override
  Future<List<TrustHistoryModel>> getTrustScoreHistory() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) throw Exception('Chưa đăng nhập');

    final response = await supabaseClient
        .from('user_penalties')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((e) => TrustHistoryModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<TrustPolicyConfigModel> getTrustPolicyConfig() async {
    try {
      final response = await supabaseClient
          .from('system_settings')
          .select('key, value');
      return TrustPolicyConfigModel.fromSettingsRows(response as List);
    } catch (_) {
      return const TrustPolicyConfigModel();
    }
  }
}
