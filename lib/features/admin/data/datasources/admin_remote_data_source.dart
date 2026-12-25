import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/core/utils/kyc_storage_helper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import '../models/admin_models.dart';

abstract class AdminRemoteDataSource {
  Future<bool> checkIsAdmin();
  Future<AdminDashboardStats> getDashboardStats();
  Future<List<KycRequestAdminModel>> getKycRequests({String? statusFilter});
  Future<bool> reviewKyc({
    required String requestId,
    required String decision, // 'verified' | 'rejected'
    String? rejectionReason,
  });

  Future<List<AnimalReportModel>> getAllReports({String? statusFilter});
  Future<ExactLocationResult> unlockExactLocation({
    required String reportId,
    required String reason,
  });
  Future<void> updateReportStatus({
    required String reportId,
    required String newStatus,
    String? adminNote,
  });
  Future<void> deleteReport({
    required String reportId,
    required String reason,
  });
  Future<List<Map<String, dynamic>>> getReportHistory(String reportId);
  Future<List<Map<String, dynamic>>> getReportChats(String reportId);

  Future<List<ReportDisputeAdminModel>> getDisputes({String? statusFilter});
  Future<void> resolveDispute({
    required String disputeId,
    required String decision, // 'CONFIRMED_VIOLATION' | 'DISMISSED'
    required String resolutionNote,
    bool markReportFake = false,
  });

  Future<List<UserModel>> getAllUsers({
    String? roleFilter,
    String? statusFilter,
    String? searchQuery,
  });
  Future<List<UserPenaltyAdminModel>> getUserPenalties(String userId);
  Future<bool> applyPenalty({
    required String userId,
    required String actionType,
    required int pointsDelta,
    required String reason,
    String? relatedReportId,
    int? suspendDays,
  });
  Future<void> updateUserRole({
    required String userId,
    required String newRole,
    required String reason,
  });
  Future<void> sendDirectNotification({
    required String userId,
    required String title,
    required String body,
  });

  Future<List<AdoptionAdminModel>> getAdoptionTrackings({bool? onlyUnverified});
  Future<void> verifyAdoptionTracking({
    required String trackingId,
    required bool isApproved,
    required String adminNote,
  });
  Future<Map<String, dynamic>> triggerAutoOverdueScan();

  Future<int> broadcastNotification({
    required String title,
    required String body,
    required String targetRole, // 'ALL', 'rescuer', 'reporter', 'admin'
  });

  Future<List<AdminInviteCodeModel>> getInviteCodes();
  Future<void> createInviteCode({
    required String code,
    required int maxUses,
    int? expiresDays,
    String? note,
  });
  Future<void> revokeInviteCode(String codeId);

  Future<List<SystemSettingModel>> getSystemSettings();
  Future<void> updateSystemSetting({
    required String key,
    required String value,
    required String reason,
  });

  Future<List<AdminAuditLogModel>> getAuditLogs({int limit = 80});
}

class AdminRemoteDataSourceImpl implements AdminRemoteDataSource {
  final SupabaseClient supabaseClient;

  AdminRemoteDataSourceImpl(this.supabaseClient);

  @override
  Future<bool> checkIsAdmin() async {
    try {
      final res = await supabaseClient.rpc('is_admin');
      if (res == true) return true;
    } catch (_) {}

    final uid = supabaseClient.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final row = await supabaseClient
          .from('users')
          .select('role, account_status')
          .eq('id', uid)
          .maybeSingle();
      return row != null &&
          row['role'] == 'admin' &&
          row['account_status'] == 'active';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AdminDashboardStats> getDashboardStats() async {
    int pendingKyc = 0;
    int pendingDisputes = 0;
    int openReports = 0;
    int inProgressReports = 0;
    int pendingAdoption = 0;
    int totalUsers = 0;
    int rescuers = 0;
    int restrictedUsers = 0;

    try {
      final kycRows = await supabaseClient
          .from('kyc_requests')
          .select('id')
          .eq('status', 'pending');
      pendingKyc = (kycRows as List).length;
    } catch (_) {}

    try {
      final disputeRows = await supabaseClient
          .from('report_disputes')
          .select('id')
          .eq('status', 'PENDING');
      pendingDisputes = (disputeRows as List).length;
    } catch (_) {}

    try {
      final reportRows = await supabaseClient
          .from('animal_reports')
          .select('status');
      for (final r in (reportRows as List)) {
        final st = r['status']?.toString();
        if (st == 'OPEN' || st == 'PENDING_REVIEW') openReports++;
        if (st == 'IN_PROGRESS') inProgressReports++;
      }
    } catch (_) {}

    try {
      final adoptionRows = await supabaseClient
          .from('adoption_tracking')
          .select('verified_by_admin')
          .eq('verified_by_admin', false);
      pendingAdoption = (adoptionRows as List).length;
    } catch (_) {}

    try {
      final userRows = await supabaseClient
          .from('users')
          .select('role, account_status');
      final list = userRows as List;
      totalUsers = list.length;
      for (final u in list) {
        if (u['role'] == 'rescuer') rescuers++;
        if (u['account_status'] != 'active') restrictedUsers++;
      }
    } catch (_) {}

    return AdminDashboardStats(
      pendingKycCount: pendingKyc,
      pendingDisputesCount: pendingDisputes,
      openReportsCount: openReports,
      inProgressReportsCount: inProgressReports,
      pendingAdoptionVerifyCount: pendingAdoption,
      totalUsersCount: totalUsers,
      rescuersCount: rescuers,
      restrictedUsersCount: restrictedUsers,
    );
  }

  @override
  Future<List<KycRequestAdminModel>> getKycRequests({String? statusFilter}) async {
    var query = supabaseClient
        .from('kyc_requests')
        .select('*, user:users!kyc_requests_user_id_fkey(full_name, phone_number, trust_score)');

    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'ALL') {
      query = query.eq('status', statusFilter);
    }

    final response = await query.order('created_at', ascending: false);
    final rows = (response as List)
        .map((json) => Map<String, dynamic>.from(json))
        .toList();

    return Future.wait(rows.map((json) async {
      final signed = await Future.wait([
        KycStorageHelper.resolveSignedUrl(
          supabaseClient,
          json['front_id_image_url']?.toString(),
        ),
        KycStorageHelper.resolveSignedUrl(
          supabaseClient,
          json['back_id_image_url']?.toString(),
        ),
        KycStorageHelper.resolveSignedUrl(
          supabaseClient,
          json['selfie_image_url']?.toString(),
        ),
      ]);
      json['front_id_image_url'] = signed[0];
      json['back_id_image_url'] = signed[1];
      json['selfie_image_url'] = signed[2];
      return KycRequestAdminModel.fromJson(json);
    }));
  }

  @override
  Future<bool> reviewKyc({
    required String requestId,
    required String decision,
    String? rejectionReason,
  }) async {
    final res = await supabaseClient.rpc('admin_review_kyc', params: {
      'p_request_id': requestId,
      'p_decision': decision,
      'p_rejection_reason': rejectionReason,
    });
    return res == true;
  }

  @override
  Future<List<AnimalReportModel>> getAllReports({String? statusFilter}) async {
    var query = supabaseClient.from('animal_reports').select();
    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'ALL') {
      query = query.eq('status', statusFilter);
    }
    final response = await query.order('created_at', ascending: false);
    return (response as List)
        .map((json) => AnimalReportModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  @override
  Future<ExactLocationResult> unlockExactLocation({
    required String reportId,
    required String reason,
  }) async {
    if (reason.trim().length < 5) {
      throw Exception('Bắt buộc nhập lý do tối thiểu 5 ký tự để mở khóa tọa độ gốc.');
    }
    final res = await supabaseClient.rpc('admin_get_exact_location', params: {
      'p_report_id': reportId,
      'p_reason': reason.trim(),
    });

    if (res is List && res.isNotEmpty) {
      return ExactLocationResult.fromJson(Map<String, dynamic>.from(res.first));
    } else if (res is Map) {
      return ExactLocationResult.fromJson(Map<String, dynamic>.from(res));
    }
    throw Exception('Không tìm thấy tọa độ gốc trong két sắt cho ca báo cáo này.');
  }

  @override
  Future<void> updateReportStatus({
    required String reportId,
    required String newStatus,
    String? adminNote,
  }) async {
    try {
      await supabaseClient.rpc('admin_update_report_status', params: {
        'p_report_id': reportId,
        'p_new_status': newStatus,
        'p_reason': (adminNote != null && adminNote.trim().isNotEmpty)
            ? adminNote.trim()
            : 'Quản trị viên cập nhật trạng thái',
      });
      return;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202' && !e.message.contains('Could not find the function')) {
        throw Exception(e.message);
      }
    }

    final updateData = <String, dynamic>{'status': newStatus};
    if (adminNote != null && adminNote.trim().isNotEmpty) {
      updateData['rescue_note'] = '[ADMIN]: ${adminNote.trim()}';
    }
    if (newStatus == 'OPEN') {
      updateData['rescuer_id'] = null;
    }
    await supabaseClient.from('animal_reports').update(updateData).eq('id', reportId);
  }

  @override
  Future<void> deleteReport({
    required String reportId,
    required String reason,
  }) async {
    try {
      await supabaseClient.rpc('admin_delete_report', params: {
        'p_report_id': reportId,
        'p_reason': reason.trim(),
      });
      return;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202' && !e.message.contains('Could not find the function')) {
        throw Exception(e.message);
      }
    }
    await supabaseClient.from('animal_reports').delete().eq('id', reportId);
  }

  @override
  Future<List<Map<String, dynamic>>> getReportHistory(String reportId) async {
    final res = await supabaseClient
        .from('report_status_history')
        .select('*, changer:users!report_status_history_changed_by_fkey(full_name)')
        .eq('report_id', reportId)
        .order('created_at', ascending: false);
    return (res as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> getReportChats(String reportId) async {
    final res = await supabaseClient
        .from('rescue_chats')
        .select()
        .eq('report_id', reportId)
        .order('created_at', ascending: true);
    return (res as List).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  @override
  Future<List<ReportDisputeAdminModel>> getDisputes({String? statusFilter}) async {
    var query = supabaseClient.from('report_disputes').select(
          '*, animal_reports(animal_type, image_url), flagger:users!report_disputes_flagged_by_fkey(full_name), accused:users!report_disputes_accused_user_id_fkey(full_name)',
        );
    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'ALL') {
      query = query.eq('status', statusFilter);
    }
    final res = await query.order('created_at', ascending: false);
    return (res as List)
        .map((json) => ReportDisputeAdminModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  @override
  Future<void> resolveDispute({
    required String disputeId,
    required String decision,
    required String resolutionNote,
    bool markReportFake = false,
  }) async {
    try {
      await supabaseClient.rpc('admin_resolve_dispute', params: {
        'p_dispute_id': disputeId,
        'p_decision': decision,
        'p_resolution_note': resolutionNote.trim(),
        'p_mark_report_fake': markReportFake,
      });
      return;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202' && !e.message.contains('Could not find the function')) {
        throw Exception(e.message);
      }
    }

    final adminId = supabaseClient.auth.currentUser?.id;
    await supabaseClient.from('report_disputes').update({
      'status': decision,
      'resolved_by': adminId,
      'resolution_note': resolutionNote.trim(),
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', disputeId);
  }

  @override
  Future<List<UserModel>> getAllUsers({
    String? roleFilter,
    String? statusFilter,
    String? searchQuery,
  }) async {
    var query = supabaseClient.from('users').select();
    if (roleFilter != null && roleFilter.isNotEmpty && roleFilter != 'ALL') {
      query = query.eq('role', roleFilter);
    }
    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'ALL') {
      query = query.eq('account_status', statusFilter);
    }
    final res = await query.order('created_at', ascending: false);
    var users = (res as List)
        .map((json) => UserModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim().toLowerCase();
      users = users.where((u) {
        return u.fullName.toLowerCase().contains(q) ||
            u.phoneNumber.toLowerCase().contains(q) ||
            u.id.toLowerCase().contains(q);
      }).toList();
    }
    return users;
  }

  @override
  Future<List<UserPenaltyAdminModel>> getUserPenalties(String userId) async {
    final res = await supabaseClient
        .from('user_penalties')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return (res as List)
        .map((json) => UserPenaltyAdminModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  @override
  Future<bool> applyPenalty({
    required String userId,
    required String actionType,
    required int pointsDelta,
    required String reason,
    String? relatedReportId,
    int? suspendDays,
  }) async {
    final res = await supabaseClient.rpc('admin_apply_penalty', params: {
      'p_user_id': userId,
      'p_action_type': actionType,
      'p_points_delta': pointsDelta,
      'p_reason': reason.trim(),
      'p_related_report_id':
          (relatedReportId != null && relatedReportId.trim().isNotEmpty)
              ? relatedReportId.trim()
              : null,
      'p_suspend_days': suspendDays,
    });
    return res == true;
  }

  @override
  Future<void> updateUserRole({
    required String userId,
    required String newRole,
    required String reason,
  }) async {
    await supabaseClient.rpc('admin_update_user_role', params: {
      'p_user_id': userId,
      'p_new_role': newRole,
      'p_reason': reason.trim(),
    });
  }

  @override
  Future<void> sendDirectNotification({
    required String userId,
    required String title,
    required String body,
  }) async {
    await supabaseClient.from('notifications').insert({
      'user_id': userId,
      'title': title.trim(),
      'body': body.trim(),
      'type': 'SYSTEM',
    });
  }

  @override
  Future<List<AdoptionAdminModel>> getAdoptionTrackings({bool? onlyUnverified}) async {
    var query = supabaseClient.from('adoption_tracking').select(
          '*, animal_reports(animal_type, image_url), adopter:users!adoption_tracking_adopter_id_fkey(full_name, phone_number)',
        );
    if (onlyUnverified == true) {
      query = query.eq('verified_by_admin', false);
    }
    final res = await query.order('created_at', ascending: false);
    return (res as List)
        .map((json) => AdoptionAdminModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  @override
  Future<void> verifyAdoptionTracking({
    required String trackingId,
    required bool isApproved,
    required String adminNote,
  }) async {
    try {
      await supabaseClient.rpc('admin_verify_adoption', params: {
        'p_tracking_id': trackingId,
        'p_is_approved': isApproved,
        'p_admin_note': adminNote.trim(),
      });
      return;
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202' && !e.message.contains('Could not find the function')) {
        throw Exception(e.message);
      }
    }

    final adminId = supabaseClient.auth.currentUser?.id;
    await supabaseClient.from('adoption_tracking').update({
      'verified_by_admin': isApproved,
      'verified_by': adminId,
      'admin_note': adminNote.trim(),
      'verified_at': DateTime.now().toUtc().toIso8601String(),
      'tracking_status': isApproved ? 'COMPLETED' : 'FAILED',
    }).eq('id', trackingId);
  }

  @override
  Future<Map<String, dynamic>> triggerAutoOverdueScan() async {
    final res = await supabaseClient.rpc('sync_adoption_overdue_penalties', params: {
      'p_is_demo_mode': AppConfig.isDemoMode,
    });
    if (res is Map) {
      return Map<String, dynamic>.from(res);
    }
    return {'newly_penalized_weeks': 0, 'total_deducted_points': 0};
  }

  @override
  Future<int> broadcastNotification({
    required String title,
    required String body,
    required String targetRole,
  }) async {
    final res = await supabaseClient.rpc('admin_broadcast_notification', params: {
      'p_title': title.trim(),
      'p_body': body.trim(),
      'p_target_role': targetRole,
    });
    return (res as num?)?.toInt() ?? 0;
  }

  @override
  Future<List<AdminInviteCodeModel>> getInviteCodes() async {
    try {
      final res = await supabaseClient
          .from('admin_invite_codes')
          .select()
          .order('created_at', ascending: false);
      return (res as List)
          .map((json) => AdminInviteCodeModel.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> createInviteCode({
    required String code,
    required int maxUses,
    int? expiresDays,
    String? note,
  }) async {
    await supabaseClient.rpc('admin_create_invite_code', params: {
      'p_code': code.trim().toUpperCase(),
      'p_max_uses': maxUses,
      'p_expires_days': expiresDays,
      'p_note': note?.trim(),
    });
  }

  @override
  Future<void> revokeInviteCode(String codeId) async {
    await supabaseClient.rpc('admin_revoke_invite_code', params: {
      'p_code_id': codeId,
    });
  }

  @override
  Future<List<SystemSettingModel>> getSystemSettings() async {
    try {
      final res = await supabaseClient
          .from('system_settings')
          .select()
          .order('key', ascending: true);
      return (res as List)
          .map((json) => SystemSettingModel.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> updateSystemSetting({
    required String key,
    required String value,
    required String reason,
  }) async {
    await supabaseClient.rpc('admin_update_system_setting', params: {
      'p_key': key,
      'p_value': value.trim(),
      'p_reason': reason.trim(),
    });
  }

  @override
  Future<List<AdminAuditLogModel>> getAuditLogs({int limit = 80}) async {
    final res = await supabaseClient
        .from('admin_audit_logs')
        .select('*, admin:users!admin_audit_logs_admin_id_fkey(full_name)')
        .order('created_at', ascending: false)
        .limit(limit);
    return (res as List)
        .map((json) => AdminAuditLogModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }
}
