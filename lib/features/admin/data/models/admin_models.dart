class AdminDashboardStats {
  final int pendingKycCount;
  final int pendingDisputesCount;
  final int openReportsCount;
  final int inProgressReportsCount;
  final int pendingAdoptionVerifyCount;
  final int totalUsersCount;
  final int rescuersCount;
  final int restrictedUsersCount;

  const AdminDashboardStats({
    this.pendingKycCount = 0,
    this.pendingDisputesCount = 0,
    this.openReportsCount = 0,
    this.inProgressReportsCount = 0,
    this.pendingAdoptionVerifyCount = 0,
    this.totalUsersCount = 0,
    this.rescuersCount = 0,
    this.restrictedUsersCount = 0,
  });
}

class KycRequestAdminModel {
  final String id;
  final String userId;
  final String userFullName;
  final String userPhone;
  final int userTrustScore;
  final String idCardNumberHash;
  final String frontIdImageUrl;
  final String backIdImageUrl;
  final String selfieImageUrl;
  final String submittedPhone;
  final String status; // unverified, pending, verified, rejected
  final String? reviewedBy;
  final String? rejectionReason;
  final DateTime? reviewedAt;
  final DateTime createdAt;

  KycRequestAdminModel({
    required this.id,
    required this.userId,
    required this.userFullName,
    required this.userPhone,
    required this.userTrustScore,
    required this.idCardNumberHash,
    required this.frontIdImageUrl,
    required this.backIdImageUrl,
    required this.selfieImageUrl,
    required this.submittedPhone,
    required this.status,
    this.reviewedBy,
    this.rejectionReason,
    this.reviewedAt,
    required this.createdAt,
  });

  factory KycRequestAdminModel.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : (json['users'] is Map<String, dynamic> ? json['users'] as Map<String, dynamic> : null);

    return KycRequestAdminModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      userFullName: userMap?['full_name']?.toString() ?? 'Người dùng',
      userPhone: userMap?['phone_number']?.toString() ?? json['submitted_phone']?.toString() ?? '',
      userTrustScore: (userMap?['trust_score'] as num?)?.toInt() ?? 50,
      idCardNumberHash: json['id_card_number_hash']?.toString() ?? '',
      frontIdImageUrl: json['front_id_image_url']?.toString() ?? '',
      backIdImageUrl: json['back_id_image_url']?.toString() ?? '',
      selfieImageUrl: json['selfie_image_url']?.toString() ?? '',
      submittedPhone: json['submitted_phone']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      reviewedBy: json['reviewed_by']?.toString(),
      rejectionReason: json['rejection_reason']?.toString(),
      reviewedAt: json['reviewed_at'] != null ? DateTime.tryParse(json['reviewed_at'].toString()) : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class ReportDisputeAdminModel {
  final String id;
  final String reportId;
  final String reportAnimalType;
  final String? reportImageUrl;
  final String? flaggedBy;
  final String flaggedByName;
  final String? accusedUserId;
  final String accusedUserName;
  final String disputeType; // FAKE_SOS, GPS_MISMATCH, ABANDONED_MISSION, ABUSE_SUSPECTED
  final String evidenceDescription;
  final String? evidenceImageUrl;
  final String status; // PENDING, CONFIRMED_VIOLATION, DISMISSED
  final String? resolvedBy;
  final String? resolutionNote;
  final DateTime? resolvedAt;
  final DateTime createdAt;

  ReportDisputeAdminModel({
    required this.id,
    required this.reportId,
    required this.reportAnimalType,
    this.reportImageUrl,
    this.flaggedBy,
    required this.flaggedByName,
    this.accusedUserId,
    required this.accusedUserName,
    required this.disputeType,
    required this.evidenceDescription,
    this.evidenceImageUrl,
    required this.status,
    this.resolvedBy,
    this.resolutionNote,
    this.resolvedAt,
    required this.createdAt,
  });

  factory ReportDisputeAdminModel.fromJson(Map<String, dynamic> json) {
    final reportMap = json['animal_reports'] is Map<String, dynamic>
        ? json['animal_reports'] as Map<String, dynamic>
        : null;
    final flaggerMap = json['flagger'] is Map<String, dynamic>
        ? json['flagger'] as Map<String, dynamic>
        : null;
    final accusedMap = json['accused'] is Map<String, dynamic>
        ? json['accused'] as Map<String, dynamic>
        : null;

    return ReportDisputeAdminModel(
      id: json['id']?.toString() ?? '',
      reportId: json['report_id']?.toString() ?? '',
      reportAnimalType: reportMap?['animal_type']?.toString() ?? 'Ca SOS',
      reportImageUrl: reportMap?['image_url']?.toString(),
      flaggedBy: json['flagged_by']?.toString(),
      flaggedByName: flaggerMap?['full_name']?.toString() ?? 'Ẩn danh',
      accusedUserId: json['accused_user_id']?.toString(),
      accusedUserName: accusedMap?['full_name']?.toString() ?? 'Chưa xác định',
      disputeType: json['dispute_type']?.toString() ?? 'FAKE_SOS',
      evidenceDescription: json['evidence_description']?.toString() ?? '',
      evidenceImageUrl: json['evidence_image_url']?.toString(),
      status: json['status']?.toString() ?? 'PENDING',
      resolvedBy: json['resolved_by']?.toString(),
      resolutionNote: json['resolution_note']?.toString(),
      resolvedAt: json['resolved_at'] != null ? DateTime.tryParse(json['resolved_at'].toString()) : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class AdoptionAdminModel {
  final String id;
  final String? reportId;
  final String animalType;
  final String? petImageUrl;
  final String? adopterId;
  final String adopterName;
  final String adopterPhone;
  final String? week1Image;
  final String? week2Image;
  final String? week3Image;
  final String? week4Image;
  final String trackingStatus; // IN_PROGRESS, COMPLETED, FAILED, OVERDUE
  final int currentWeek;
  final DateTime? nextDueDate;
  final bool isOverdue;
  final bool verifiedByAdmin;
  final String? verifiedBy;
  final String? adminNote;
  final DateTime? verifiedAt;
  final int overduePenaltyCount;
  final List<int> missedWeeks;
  final DateTime createdAt;

  AdoptionAdminModel({
    required this.id,
    this.reportId,
    required this.animalType,
    this.petImageUrl,
    this.adopterId,
    required this.adopterName,
    required this.adopterPhone,
    this.week1Image,
    this.week2Image,
    this.week3Image,
    this.week4Image,
    required this.trackingStatus,
    required this.currentWeek,
    this.nextDueDate,
    required this.isOverdue,
    required this.verifiedByAdmin,
    this.verifiedBy,
    this.adminNote,
    this.verifiedAt,
    this.overduePenaltyCount = 0,
    this.missedWeeks = const [],
    required this.createdAt,
  });

  int get submittedWeeksCount {
    int count = 0;
    if (week1Image != null && week1Image!.isNotEmpty) count++;
    if (week2Image != null && week2Image!.isNotEmpty) count++;
    if (week3Image != null && week3Image!.isNotEmpty) count++;
    if (week4Image != null && week4Image!.isNotEmpty) count++;
    return count;
  }

  factory AdoptionAdminModel.fromJson(Map<String, dynamic> json) {
    final reportMap = json['animal_reports'] is Map<String, dynamic>
        ? json['animal_reports'] as Map<String, dynamic>
        : null;
    final adopterMap = json['adopter'] is Map<String, dynamic>
        ? json['adopter'] as Map<String, dynamic>
        : null;
    final rawMissed = json['missed_weeks'];
    final parsedMissed = <int>[];
    if (rawMissed is List) {
      for (final item in rawMissed) {
        if (item is num) parsedMissed.add(item.toInt());
      }
    }

    return AdoptionAdminModel(
      id: json['id']?.toString() ?? '',
      reportId: json['report_id']?.toString(),
      animalType: reportMap?['animal_type']?.toString() ?? 'Thú cưng cứu hộ',
      petImageUrl: reportMap?['image_url']?.toString(),
      adopterId: json['adopter_id']?.toString(),
      adopterName: adopterMap?['full_name']?.toString() ?? 'Hiệp sĩ nhận nuôi',
      adopterPhone: adopterMap?['phone_number']?.toString() ?? '',
      week1Image: json['week_1_image']?.toString(),
      week2Image: json['week_2_image']?.toString(),
      week3Image: json['week_3_image']?.toString(),
      week4Image: json['week_4_image']?.toString(),
      trackingStatus: json['tracking_status']?.toString() ?? 'IN_PROGRESS',
      currentWeek: (json['current_week'] as num?)?.toInt() ?? 1,
      nextDueDate: json['next_due_date'] != null ? DateTime.tryParse(json['next_due_date'].toString()) : null,
      isOverdue: json['is_overdue'] == true,
      verifiedByAdmin: json['verified_by_admin'] == true,
      verifiedBy: json['verified_by']?.toString(),
      adminNote: json['admin_note']?.toString(),
      verifiedAt: json['verified_at'] != null ? DateTime.tryParse(json['verified_at'].toString()) : null,
      overduePenaltyCount: (json['overdue_penalty_count'] as num?)?.toInt() ?? 0,
      missedWeeks: parsedMissed,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class AdminAuditLogModel {
  final String id;
  final String adminId;
  final String adminName;
  final String action;
  final String targetTable;
  final String targetId;
  final String? reason;
  final Map<String, dynamic>? oldData;
  final Map<String, dynamic>? newData;
  final DateTime createdAt;

  AdminAuditLogModel({
    required this.id,
    required this.adminId,
    required this.adminName,
    required this.action,
    required this.targetTable,
    required this.targetId,
    this.reason,
    this.oldData,
    this.newData,
    required this.createdAt,
  });

  factory AdminAuditLogModel.fromJson(Map<String, dynamic> json) {
    final adminMap = json['admin'] is Map<String, dynamic>
        ? json['admin'] as Map<String, dynamic>
        : (json['users'] is Map<String, dynamic> ? json['users'] as Map<String, dynamic> : null);

    return AdminAuditLogModel(
      id: json['id']?.toString() ?? '',
      adminId: json['admin_id']?.toString() ?? '',
      adminName: adminMap?['full_name']?.toString() ?? 'Quản trị viên',
      action: json['action']?.toString() ?? '',
      targetTable: json['target_table']?.toString() ?? '',
      targetId: json['target_id']?.toString() ?? '',
      reason: json['reason']?.toString(),
      oldData: json['old_data'] is Map<String, dynamic> ? json['old_data'] as Map<String, dynamic> : null,
      newData: json['new_data'] is Map<String, dynamic> ? json['new_data'] as Map<String, dynamic> : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class UserPenaltyAdminModel {
  final String id;
  final String userId;
  final String? adminId;
  final String? relatedReportId;
  final String actionType;
  final int pointsDelta;
  final String reason;
  final DateTime? expiresAt;
  final DateTime createdAt;

  UserPenaltyAdminModel({
    required this.id,
    required this.userId,
    this.adminId,
    this.relatedReportId,
    required this.actionType,
    required this.pointsDelta,
    required this.reason,
    this.expiresAt,
    required this.createdAt,
  });

  factory UserPenaltyAdminModel.fromJson(Map<String, dynamic> json) {
    return UserPenaltyAdminModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      adminId: json['admin_id']?.toString(),
      relatedReportId: json['related_report_id']?.toString(),
      actionType: json['action_type']?.toString() ?? '',
      pointsDelta: (json['points_delta'] as num?)?.toInt() ?? 0,
      reason: json['reason']?.toString() ?? '',
      expiresAt: json['expires_at'] != null ? DateTime.tryParse(json['expires_at'].toString()) : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class ExactLocationResult {
  final String reportId;
  final double exactLat;
  final double exactLng;

  ExactLocationResult({
    required this.reportId,
    required this.exactLat,
    required this.exactLng,
  });

  factory ExactLocationResult.fromJson(Map<String, dynamic> json) {
    return ExactLocationResult(
      reportId: json['report_id']?.toString() ?? '',
      exactLat: (json['exact_lat'] as num).toDouble(),
      exactLng: (json['exact_lng'] as num).toDouble(),
    );
  }
}

class AdminInviteCodeModel {
  final String id;
  final String code;
  final int maxUses;
  final int currentUses;
  final bool isActive;
  final String? note;
  final DateTime? expiresAt;
  final DateTime createdAt;

  AdminInviteCodeModel({
    required this.id,
    required this.code,
    required this.maxUses,
    required this.currentUses,
    required this.isActive,
    this.note,
    this.expiresAt,
    required this.createdAt,
  });

  bool get isUsable =>
      isActive &&
      currentUses < maxUses &&
      (expiresAt == null || expiresAt!.isAfter(DateTime.now().toUtc()));

  factory AdminInviteCodeModel.fromJson(Map<String, dynamic> json) {
    return AdminInviteCodeModel(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      maxUses: (json['max_uses'] as num?)?.toInt() ?? 1,
      currentUses: (json['current_uses'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] == true,
      note: json['note']?.toString(),
      expiresAt: json['expires_at'] != null ? DateTime.tryParse(json['expires_at'].toString()) : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class SystemSettingModel {
  final String key;
  final String value;
  final String description;
  final DateTime updatedAt;

  SystemSettingModel({
    required this.key,
    required this.value,
    required this.description,
    required this.updatedAt,
  });

  factory SystemSettingModel.fromJson(Map<String, dynamic> json) {
    return SystemSettingModel(
      key: json['key']?.toString() ?? '',
      value: json['value']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      updatedAt: json['updated_at'] != null
          ? (DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}
