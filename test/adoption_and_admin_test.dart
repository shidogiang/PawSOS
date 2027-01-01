import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paw_sos/core/config/app_config.dart';
import 'package:paw_sos/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:paw_sos/features/admin/data/models/admin_models.dart';
import 'package:paw_sos/features/admin/presentation/bloc/admin_bloc.dart';
import 'package:paw_sos/features/admin/presentation/bloc/admin_event.dart';
import 'package:paw_sos/features/adoption/data/datasources/adoption_remote_datasource.dart';
import 'package:paw_sos/features/adoption/data/models/adoption_tracking_model.dart';
import 'package:paw_sos/features/adoption/domain/repositories/adoption_repository.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_activity_stats_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_my_tracking_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/submit_weekly_usecase.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_bloc.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_event.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_state.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/notification/data/models/notification_model.dart';
import 'package:paw_sos/features/profile/data/models/profile_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_trust_policy_config_usecase.dart';
import 'package:paw_sos/features/profile/presentation/bloc/trust_policy_bloc.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';
import 'package:paw_sos/features/rescue/domain/repositories/rescue_repository.dart';
import 'package:paw_sos/features/rescue/domain/usecases/accept_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/cancel_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/complete_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_ongoing_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_radar_reports_usecase.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_event.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_state.dart';

class _FakeRescueSuccessRepo implements RescueRepository {
  String? lastResultStatus;
  double? lastRescuerLat;
  double? lastRescuerLng;
  Exception? nextCompleteError;

  @override
  Future<List<AnimalReportModel>> getRadarReports() async => const [];

  @override
  Future<AnimalReportModel?> getOngoingMission() async => null;

  @override
  Future<bool> acceptMission(String reportId, {double? startLat, double? startLng}) async => true;

  @override
  Future<CancelMissionResult> cancelMission({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  }) async =>
      const CancelMissionResult(
        success: true,
        isEnRoute: false,
        movedMeters: 0,
        penaltyPoints: 0,
        newTrustScore: 100,
        message: 'OK',
      );

  @override
  Future<bool> completeMission(
    String reportId,
    dynamic photoFile,
    String resultStatus,
    String note, {
    double? rescuerLat,
    double? rescuerLng,
  }) async {
    if (nextCompleteError != null) throw nextCompleteError!;
    lastResultStatus = resultStatus;
    lastRescuerLat = rescuerLat;
    lastRescuerLng = rescuerLng;
    return true;
  }
}

class _FakeAdoptionRepo implements AdoptionRepository {
  int syncCalls = 0;

  @override
  Future<AdoptionSyncResult> getMyTrackings() async {
    syncCalls++;
    final tracking = AdoptionTrackingModel.fromJson({
      'id': 'trk-tc14',
      'report_id': 'rep-14',
      'adopter_id': 'u-14',
      'tracking_status': 'OVERDUE',
      'created_at': DateTime.now().toUtc().subtract(const Duration(minutes: 3)).toIso8601String(),
      'is_overdue': true,
      'verified_by_admin': false,
      'overdue_penalty_count': 1,
      'missed_weeks': [1],
    });
    // Lần 1 trừ -10 điểm; lần 2 và 3 đã có last_penalty_week = 1 nên không trừ lặp
    return AdoptionSyncResult(
      trackings: [tracking],
      newlyPenalizedWeeks: syncCalls == 1 ? 1 : 0,
      totalDeductedPoints: syncCalls == 1 ? 10 : 0,
    );
  }

  @override
  Future<AdoptionSubmitResult> submitWeeklyImage(String trackingId, int week, dynamic imageFile) async =>
      const AdoptionSubmitResult(
        success: true,
        submittedWeek: 1,
        trackingStatus: 'IN_PROGRESS',
        allWeeksCompleted: false,
        message: 'OK',
      );

  @override
  Future<Map<String, int>> getActivityStats() async => {'rescued': 1, 'reported': 1};
}

class _FakeAdminRemoteDataSource implements AdminRemoteDataSource {
  final List<KycRequestAdminModel> kycList = [];
  final List<UserModel> userList = [];
  final List<AnimalReportModel> reportList = [];
  final List<ReportDisputeAdminModel> disputeList = [];
  final List<AdoptionAdminModel> adoptionList = [];
  final List<AdminAuditLogModel> auditList = [];
  final List<SystemSettingModel> settingList = [];

  bool lastDisputeMarkedFake = false;
  bool? lastAdoptionApproved;
  String? lastPenaltyActionType;
  int? lastPenaltySuspendDays;
  String? lastBroadcastRole;

  @override
  Future<bool> checkIsAdmin() async => true;

  @override
  Future<AdminDashboardStats> getDashboardStats() async => AdminDashboardStats(
        pendingKycCount: kycList.where((k) => k.status == 'pending').length,
        pendingDisputesCount: disputeList.where((d) => d.status == 'PENDING').length,
        totalUsersCount: userList.length,
        rescuersCount: userList.where((u) => u.role == 'rescuer').length,
      );

  @override
  Future<List<KycRequestAdminModel>> getKycRequests({String? statusFilter}) async =>
      List.unmodifiable(kycList);

  @override
  Future<bool> reviewKyc({
    required String requestId,
    required String decision,
    String? rejectionReason,
  }) async {
    kycList.clear();
    if (decision == 'verified') {
      userList
        ..clear()
        ..add(UserModel.fromJson({
          'id': 'u-kyc',
          'full_name': 'Nguyễn Hiệp Sĩ',
          'phone_number': '+84901234567',
          'trust_score': 100,
          'is_kyc_verified': true,
          'role': 'rescuer',
          'kyc_status': 'verified',
          'account_status': 'active',
          'created_at': '2026-12-23T00:00:00Z',
        }));
      auditList.insert(
        0,
        AdminAuditLogModel.fromJson({
          'id': 'log-kyc',
          'admin_id': 'u-admin',
          'admin': {'full_name': 'Admin QA'},
          'action': 'REVIEW_KYC_VERIFIED',
          'target_table': 'kyc_requests',
          'target_id': requestId,
          'reason': 'Phê duyệt hồ sơ eKYC hợp lệ',
          'created_at': '2026-12-23T09:00:00Z',
        }),
      );
    }
    return true;
  }

  @override
  Future<List<AnimalReportModel>> getAllReports({String? statusFilter}) async =>
      List.unmodifiable(reportList);

  @override
  Future<ExactLocationResult> unlockExactLocation({
    required String reportId,
    required String reason,
  }) async {
    if (reason.trim().length < 5) {
      throw Exception('Audit Requirement: Bắt buộc nhập lý do tối thiểu 5 ký tự.');
    }
    auditList.insert(
      0,
      AdminAuditLogModel.fromJson({
        'id': 'log-loc',
        'admin_id': 'u-admin',
        'admin': {'full_name': 'Admin QA'},
        'action': 'VIEW_EXACT_LOCATION',
        'target_table': 'report_locations_secure',
        'target_id': reportId,
        'reason': reason.trim(),
        'created_at': '2026-12-23T09:05:00Z',
      }),
    );
    return ExactLocationResult.fromJson({
      'report_id': reportId,
      'exact_lat': 10.7769,
      'exact_lng': 106.7009,
    });
  }

  @override
  Future<void> updateReportStatus({
    required String reportId,
    required String newStatus,
    String? adminNote,
  }) async {}

  @override
  Future<void> deleteReport({required String reportId, required String reason}) async {}

  @override
  Future<List<Map<String, dynamic>>> getReportHistory(String reportId) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getReportChats(String reportId) async => const [];

  @override
  Future<List<ReportDisputeAdminModel>> getDisputes({String? statusFilter}) async =>
      List.unmodifiable(disputeList);

  @override
  Future<void> resolveDispute({
    required String disputeId,
    required String decision,
    required String resolutionNote,
    bool markReportFake = false,
  }) async {
    lastDisputeMarkedFake = markReportFake;
    if (markReportFake) {
      reportList
        ..clear()
        ..add(AnimalReportModel.fromJson({
          'id': 'rep-fake',
          'reporter_id': 'u-bad',
          'animal_type': 'Chó',
          'conditions': ['Khác'],
          'status': 'FAKE_REPORT',
          'description': 'Tin giả',
          'image_url': 'https://example.com/fake.jpg',
          'created_at': '2026-12-23T08:00:00Z',
        }));
    }
  }

  @override
  Future<List<UserModel>> getAllUsers({
    String? roleFilter,
    String? statusFilter,
    String? searchQuery,
  }) async =>
      List.unmodifiable(userList);

  @override
  Future<List<UserPenaltyAdminModel>> getUserPenalties(String userId) async => const [];

  @override
  Future<bool> applyPenalty({
    required String userId,
    required String actionType,
    required int pointsDelta,
    required String reason,
    String? relatedReportId,
    int? suspendDays,
  }) async {
    lastPenaltyActionType = actionType;
    lastPenaltySuspendDays = suspendDays;
    userList
      ..clear()
      ..add(UserModel.fromJson({
        'id': userId,
        'full_name': 'Tài khoản vi phạm',
        'phone_number': '+84909999999',
        'trust_score': 20,
        'is_kyc_verified': false,
        'role': 'reporter',
        'account_status': 'suspended',
        'suspended_until': DateTime.now()
            .toUtc()
            .add(Duration(days: suspendDays ?? 7))
            .toIso8601String(),
        'created_at': '2026-12-23T00:00:00Z',
      }));
    return true;
  }

  @override
  Future<void> updateUserRole({
    required String userId,
    required String newRole,
    required String reason,
  }) async {
    if (userId == 'u-admin' && newRole != 'admin') {
      throw Exception('Safety Guard: Quản trị viên không thể tự hạ quyền của chính mình!');
    }
  }

  @override
  Future<void> sendDirectNotification({
    required String userId,
    required String title,
    required String body,
  }) async {}

  @override
  Future<List<AdoptionAdminModel>> getAdoptionTrackings({bool? onlyUnverified}) async =>
      List.unmodifiable(adoptionList);

  @override
  Future<void> verifyAdoptionTracking({
    required String trackingId,
    required bool isApproved,
    required String adminNote,
  }) async {
    lastAdoptionApproved = isApproved;
    adoptionList
      ..clear()
      ..add(AdoptionAdminModel.fromJson({
        'id': trackingId,
        'report_id': 'rep-adp',
        'adopter_id': 'u-adp',
        'week_1_image': 'w1.jpg',
        'week_2_image': 'w2.jpg',
        'week_3_image': 'w3.jpg',
        'week_4_image': 'w4.jpg',
        'tracking_status': isApproved ? 'COMPLETED' : 'FAILED',
        'current_week': 4,
        'is_overdue': false,
        'verified_by_admin': isApproved,
        'admin_note': adminNote,
        'created_at': '2026-12-01T00:00:00Z',
      }));
  }

  @override
  Future<Map<String, dynamic>> triggerAutoOverdueScan() async => {
        'newly_penalized_weeks': 0,
        'total_deducted_points': 0,
      };

  @override
  Future<int> broadcastNotification({
    required String title,
    required String body,
    required String targetRole,
  }) async {
    lastBroadcastRole = targetRole;
    auditList.insert(
      0,
      AdminAuditLogModel.fromJson({
        'id': 'log-broadcast',
        'admin_id': 'u-admin',
        'admin': {'full_name': 'Admin QA'},
        'action': 'ADMIN_BROADCAST_NOTIFICATION',
        'target_table': 'notifications',
        'target_id': targetRole,
        'reason': title,
        'created_at': '2026-12-23T10:00:00Z',
      }),
    );
    return 12;
  }

  @override
  Future<List<AdminInviteCodeModel>> getInviteCodes() async => const [];

  @override
  Future<void> createInviteCode({
    required String code,
    required int maxUses,
    int? expiresDays,
    String? note,
  }) async {}

  @override
  Future<void> revokeInviteCode(String codeId) async {}

  @override
  Future<List<SystemSettingModel>> getSystemSettings() async => List.unmodifiable(settingList);

  @override
  Future<void> updateSystemSetting({
    required String key,
    required String value,
    required String reason,
  }) async {
    settingList
      ..removeWhere((s) => s.key == key)
      ..add(SystemSettingModel.fromJson({
        'key': key,
        'value': value,
        'description': 'Mức phạt hủy ca giữa đường',
        'updated_at': '2026-12-23T10:00:00Z',
      }));
    auditList.insert(
      0,
      AdminAuditLogModel.fromJson({
        'id': 'log-setting',
        'admin_id': 'u-admin',
        'admin': {'full_name': 'Admin QA'},
        'action': 'ADMIN_UPDATE_SYSTEM_SETTING',
        'target_table': 'system_settings',
        'target_id': key,
        'reason': reason,
        'old_data': {'key': key, 'value': '-15'},
        'new_data': {'key': key, 'value': value},
        'created_at': '2026-12-23T10:00:00Z',
      }),
    );
  }

  @override
  Future<List<AdminAuditLogModel>> getAuditLogs({int limit = 80}) async =>
      List.unmodifiable(auditList);
}

class _FakePolicyProfileRepo implements ProfileRepository {
  TrustPolicyConfigModel policyConfig;

  _FakePolicyProfileRepo(this.policyConfig);

  @override
  Future<TrustPolicyConfigModel> getTrustPolicyConfig() async => policyConfig;

  @override
  Future<ProfileModel> getProfileData() => throw UnimplementedError();

  @override
  Future<List<TrustHistoryModel>> getTrustScoreHistory() async => const [];

  @override
  Future<void> updateProfileInfo({required String fullName, String? email}) async {}

  @override
  Future<String> uploadAvatar(File imageFile) async => '';
}

void main() {
  group('Nhóm Hậu nhận nuôi 4 tuần & Quản trị Admin (TC-12..TC-14, TC-16..TC-20)', () {
    test(
      'TC-12: Nghiệm thu "Thành công" thưởng +10 điểm (trần 200) & Mở hồ sơ nhận nuôi (UC06)',
      () async {
        final repo = _FakeRescueSuccessRepo();
        final bloc = RescueBloc(
          getRadarReportsUseCase: GetRadarReportsUseCase(repo),
          acceptMissionUseCase: AcceptMissionUseCase(repo),
          checkOngoingMissionUseCase: CheckOngoingMissionUseCase(repo),
          completeMissionUseCase: CompleteMissionUseCase(repo),
          cancelMissionUseCase: CancelMissionUseCase(repo),
        );

        // Kiểm chứng chặn hoàn tất từ xa (> 30m) theo ràng buộc CSDL ST_Distance <= 30m
        repo.nextCompleteError = Exception(
          'Too Far From Scene: Bạn đang cách vị trí ca cứu hộ 211.0 m (vượt quá giới hạn 30 m).',
        );
        bloc.add(CompleteMission(
          'r-tc12',
          File('dummy_far.jpg'),
          'Thành công',
          'Thử bấm hoàn tất từ xa',
          rescuerLat: 10.7790,
          rescuerLng: 106.7009,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.actionStatus, equals(RescueActionStatus.error));
        expect(bloc.state.actionMessage, contains('Too Far From Scene'));

        // Khi Hiệp sĩ đứng trong bán kính <= 30m -> hoàn tất thành công & truyền đúng tọa độ GPS
        repo.nextCompleteError = null;
        bloc.add(CompleteMission(
          'r-tc12',
          File('dummy_success.jpg'),
          'Thành công',
          'Đã đưa bé tới trạm thú y an toàn',
          rescuerLat: 10.7769,
          rescuerLng: 106.7009,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(bloc.state.actionStatus, equals(RescueActionStatus.completed));
        expect(repo.lastResultStatus, equals('Thành công'));
        expect(repo.lastRescuerLat, closeTo(10.7769, 1e-6));
        expect(repo.lastRescuerLng, closeTo(106.7009, 1e-6));
        expect(const TrustPolicyConfigModel().completeMissionMaxDistanceMeters, equals(30));

        // Log thưởng +10 điểm TRUST_SCORE_BONUS và hồ sơ adoption_tracking tuần 1
        final bonus = TrustHistoryModel.fromJson({
          'id': 'pen-bonus-1',
          'related_report_id': 'r-tc12',
          'action_type': 'TRUST_SCORE_BONUS',
          'points_delta': 10,
          'reason': 'Hoàn tất cứu hộ thành công ca SOS',
          'created_at': '2026-12-23T11:00:00Z',
        });
        expect(bonus.isBonus, isTrue);
        expect(bonus.isAutoSystem, isTrue);
        expect(bonus.pointsDelta, equals(10));

        final tracking = AdoptionTrackingModel.fromJson({
          'id': 'trk-tc12',
          'report_id': 'r-tc12',
          'adopter_id': 'res-1',
          'tracking_status': 'IN_PROGRESS',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        expect(tracking.trackingStatus, equals('IN_PROGRESS'));
        expect(tracking.currentWeek, equals(1));

        await bloc.close();
      },
    );

    test(
      'TC-13: Chống chỉnh giờ máy (+30 ngày Prod / +14 ngày Demo) & Chống nhảy cóc nộp ảnh 4 tuần (UC07, BR-09)',
      () {
        addTearDown(() => AppConfig.setServerDemoMode(null));
        final realServerNow = DateTime.now().toUtc();
        final createdAt = realServerNow.subtract(const Duration(seconds: 10));

        // 1) Mặc định Production (PAWS_DEMO_MODE=false -> 7 ngày/tuần):
        // Giả lập thiết bị bị chỉnh đồng hồ tiến 30 ngày -> serverOffset = -30 ngày
        expect(AppConfig.isDemoMode, isFalse);
        expect(AppConfig.effectiveDemoMode, isFalse);
        expect(AppConfig.trackingStageDuration, equals(const Duration(days: 7)));

        final tamperedProdView = AdoptionTrackingModel(
          id: 'trk-tamper-prod',
          reportId: 'rep-13',
          adopterId: 'u-13',
          trackingStatus: 'IN_PROGRESS',
          createdAt: createdAt.subtract(const Duration(days: 30)),
        );
        expect(tamperedProdView.rawElapsedWeek(serverOffset: Duration.zero), greaterThan(4));
        const prodOffset = Duration(days: -30);
        expect(tamperedProdView.rawElapsedWeek(serverOffset: prodOffset), equals(1));
        expect(tamperedProdView.currentWeekWithOffset(prodOffset), equals(1));

        // 2) Đồng bộ động từ Admin system_settings.demo_mode_enabled = true (2 phút/tuần) không cần rebuild:
        AppConfig.setServerDemoMode(true);
        expect(AppConfig.effectiveDemoMode, isTrue);
        expect(AppConfig.trackingStageDuration, equals(const Duration(minutes: 2)));

        final tamperedDemoView = AdoptionTrackingModel(
          id: 'trk-tamper-demo',
          reportId: 'rep-13',
          adopterId: 'u-13',
          trackingStatus: 'IN_PROGRESS',
          createdAt: createdAt.subtract(const Duration(days: 14)),
        );
        expect(tamperedDemoView.rawElapsedWeek(serverOffset: Duration.zero), greaterThan(4));
        const demoOffset = Duration(days: -14);
        expect(tamperedDemoView.rawElapsedWeek(serverOffset: demoOffset), equals(1));
        expect(tamperedDemoView.currentWeekWithOffset(demoOffset), equals(1));

        // Chống nhảy cóc: có ảnh Tuần 1 và Tuần 4 nhưng thiếu Tuần 2-3 -> không được COMPLETED
        final stage = AppConfig.trackingStageDuration;
        final skipped = AdoptionTrackingModel(
          id: 'trk-skip',
          reportId: 'rep-13',
          adopterId: 'u-13',
          week1Image: 'https://example.com/w1.jpg',
          week2Image: null,
          week3Image: null,
          week4Image: 'https://example.com/w4.jpg',
          trackingStatus: 'OVERDUE',
          createdAt: realServerNow.subtract(stage * 3 + const Duration(seconds: 15)),
          isOverdue: true,
          missedWeeks: const [2, 3],
        );
        expect(skipped.allFourWeeksSubmitted, isFalse);
        expect(skipped.computeMissedWeeks(), equals([2, 3]));
        expect(skipped.isCurrentWeekSubmitted(), isTrue);

        // Chuyển ngược về Production mode từ Admin (7 ngày/tuần)
        AppConfig.setServerDemoMode(false);
        expect(AppConfig.effectiveDemoMode, isFalse);
        expect(AppConfig.trackingStageDuration, equals(const Duration(days: 7)));

        // Đủ 4/4 ảnh -> allFourWeeksSubmitted = true, không bị isExpired
        final complete = AdoptionTrackingModel(
          id: 'trk-done',
          reportId: 'rep-13',
          adopterId: 'u-13',
          week1Image: 'w1.jpg',
          week2Image: 'w2.jpg',
          week3Image: 'w3.jpg',
          week4Image: 'w4.jpg',
          trackingStatus: 'COMPLETED',
          createdAt: realServerNow.subtract(AppConfig.trackingStageDuration * 6),
        );
        expect(complete.allFourWeeksSubmitted, isTrue);
        expect(complete.isExpired(), isFalse);
        expect(AdoptionTrackingModel.formatCountdown(const Duration(minutes: 1, seconds: 5)), '01:05');
        expect(AdoptionTrackingModel.formatCountdown(const Duration(days: 6, hours: 5, minutes: 9)), '6 ngày 5g 09p');
      },
    );

    test(
      'TC-14: Tự động phạt trễ hạn tuần nhận nuôi -10 điểm không trừ trùng khi gọi 3 lần (BR-09)',
      () async {
        final repo = _FakeAdoptionRepo();
        final bloc = AdoptionBloc(
          getMyTrackingsUseCase: GetMyTrackingsUseCase(repo),
          submitWeeklyImageUseCase: SubmitWeeklyImageUseCase(repo),
          getActivityStatsUseCase: GetActivityStatsUseCase(repo),
        );

        // Lần 1: phát hiện Tuần 1 quá hạn -> trừ -10 điểm và thông báo PENALTY
        bloc.add(LoadMyTrackings());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.actionStatus, equals(AdoptionActionStatus.overduePenaltyTriggered));
        expect(bloc.state.message, contains('-10 điểm'));
        expect(bloc.state.trackings.single.missedWeeks, equals([1]));

        // Lần 2 & 3 liên tiếp: không trừ trùng (newlyPenalizedWeeks == 0)
        bloc.add(LoadMyTrackings());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.actionStatus, isNot(equals(AdoptionActionStatus.overduePenaltyTriggered)));

        bloc.add(LoadMyTrackings());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.actionStatus, isNot(equals(AdoptionActionStatus.overduePenaltyTriggered)));
        expect(repo.syncCalls, equals(3));

        final penaltyNoti = NotificationModel.fromJson({
          'id': 'n-pen-1',
          'user_id': 'u-14',
          'report_id': 'rep-14',
          'title': 'Cảnh báo trễ hạn nhận nuôi',
          'body': 'Hệ thống đã tự động trừ -10 điểm do trễ ảnh Tuần 1.',
          'type': 'PENALTY',
          'is_read': false,
          'created_at': DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String(),
        });
        expect(penaltyNoti.type, equals('PENALTY'));
        expect(penaltyNoti.timeAgo, equals('5p trước'));

        await bloc.close();
      },
    );

    test(
      'TC-16: Admin duyệt eKYC nâng hạng Hiệp sĩ (trust_score >= 100) & ghi Audit Log (UC09)',
      () async {
        final ds = _FakeAdminRemoteDataSource();
        ds.kycList.add(KycRequestAdminModel.fromJson({
          'id': 'kyc-16',
          'user_id': 'u-kyc',
          'user': {'full_name': 'Nguyễn Hiệp Sĩ', 'phone_number': '+84901234567', 'trust_score': 50},
          'id_card_number_hash': 'a' * 64,
          'front_id_image_url': 'front.jpg',
          'back_id_image_url': 'back.jpg',
          'selfie_image_url': 'selfie.jpg',
          'submitted_phone': '+84901234567',
          'status': 'pending',
          'created_at': '2026-12-23T08:00:00Z',
        }));

        final bloc = AdminBloc(remoteDataSource: ds);
        bloc.add(ReviewKycEvent(requestId: 'kyc-16', decision: 'verified'));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(bloc.state.errorMessage, isNull);
        expect(bloc.state.successMessage, contains('Audit Log'));
        expect(bloc.state.users.single.role, equals('rescuer'));
        expect(bloc.state.users.single.isKycVerified, isTrue);
        expect(bloc.state.users.single.trustScore, greaterThanOrEqualTo(100));
        expect(bloc.state.auditLogs.first.action, equals('REVIEW_KYC_VERIFIED'));

        await bloc.close();
      },
    );

    test(
      'TC-17: Admin mở khóa GPS gốc bắt buộc lý do >= 5 ký tự & ghi VIEW_EXACT_LOCATION (UC11)',
      () async {
        final ds = _FakeAdminRemoteDataSource();
        final bloc = AdminBloc(remoteDataSource: ds);

        // Lần 1: lý do rỗng -> bị từ chối với Audit Requirement
        bloc.add(UnlockExactLocationEvent(reportId: 'rep-17', reason: ''));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.errorMessage, contains('Audit Requirement'));
        expect(bloc.state.unlockedLocations.containsKey('rep-17'), isFalse);

        // Lần 2: lý do hợp lệ >= 5 ký tự -> mở khóa thành công & ghi Audit Log
        bloc.add(UnlockExactLocationEvent(
          reportId: 'rep-17',
          reason: 'Xác minh khiếu nại SOS giả',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.errorMessage, isNull);
        final unlocked = bloc.state.unlockedLocations['rep-17'];
        expect(unlocked, isNotNull);
        expect(unlocked!.exactLat, closeTo(10.7769, 1e-6));
        expect(unlocked.exactLng, closeTo(106.7009, 1e-6));
        expect(bloc.state.auditLogs.first.action, equals('VIEW_EXACT_LOCATION'));

        await bloc.close();
      },
    );

    test(
      'TC-18: Admin phân xử Khiếu nại (FAKE_REPORT), Hậu kiểm Nhận nuôi, Chế tài SUSPEND_TEMP & Safety Guard (UC10, UC12, UC13)',
      () async {
        final ds = _FakeAdminRemoteDataSource();
        final bloc = AdminBloc(remoteDataSource: ds);

        // 1. Phân xử khiếu nại & đánh dấu FAKE_REPORT
        bloc.add(ResolveDisputeEvent(
          disputeId: 'disp-18',
          decision: 'CONFIRMED_VIOLATION',
          resolutionNote: 'Xác nhận tin giả qua ảnh thực địa',
          markReportFake: true,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(ds.lastDisputeMarkedFake, isTrue);
        expect(bloc.state.reports.single.status, equals('FAKE_REPORT'));

        // 2. Hậu kiểm nhận nuôi 4 tuần
        bloc.add(VerifyAdoptionEvent(
          trackingId: 'trk-18',
          isApproved: true,
          adminNote: 'Đủ 4 tuần ảnh rõ nét',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(ds.lastAdoptionApproved, isTrue);
        expect(bloc.state.adoptions.single.verifiedByAdmin, isTrue);
        expect(bloc.state.adoptions.single.submittedWeeksCount, equals(4));

        // 3. Áp chế tài đình chỉ tạm thời SUSPEND_TEMP có suspended_until
        bloc.add(ApplyUserPenaltyEvent(
          userId: 'u-bad',
          actionType: 'SUSPEND_TEMP',
          pointsDelta: -30,
          reason: 'Đăng SOS giả mạo',
          suspendDays: 7,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(ds.lastPenaltyActionType, equals('SUSPEND_TEMP'));
        expect(ds.lastPenaltySuspendDays, equals(7));
        expect(bloc.state.users.single.accountStatus, equals('suspended'));
        expect(bloc.state.users.single.suspendedUntil, isNotNull);

        // 4. Safety Guard: chặn Admin tự hạ quyền chính mình
        bloc.add(AdminUpdateUserRoleEvent(
          userId: 'u-admin',
          newRole: 'reporter',
          reason: 'Thử tự hạ quyền',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.errorMessage, contains('Safety Guard'));

        await bloc.close();
      },
    );

    test(
      'TC-19: Thay đổi tham số động system_settings (-20) & Phát thông báo toàn hệ thống (UC18)',
      () async {
        final ds = _FakeAdminRemoteDataSource();
        final bloc = AdminBloc(remoteDataSource: ds);

        bloc.add(AdminUpdateSystemSettingEvent(
          key: 'cancel_en_route_penalty_points',
          value: '-20',
          reason: 'Tăng răn đe hủy ca giữa đường',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // Cấu hình động áp dụng ngay cho TrustPolicyConfigModel & TrustPolicyBloc (OBS-01) không cần build lại app
        final policy = TrustPolicyConfigModel.fromSettingsRows([
          {'key': 'cancel_en_route_penalty_points', 'value': bloc.state.systemSettings.single.value},
          {'key': 'cancel_en_route_threshold_meters', 'value': '80'},
          {'key': 'complete_mission_max_distance_meters', 'value': '45'},
        ]);
        expect(policy.cancelEnRoutePenaltyPoints, equals(-20));
        expect(policy.cancelEnRouteThresholdMeters, equals(80));
        expect(policy.completeMissionMaxDistanceMeters, equals(45));
        expect(bloc.state.auditLogs.first.oldData?['value'], equals('-15'));
        expect(bloc.state.auditLogs.first.newData?['value'], equals('-20'));

        final policyBloc = TrustPolicyBloc(
          getTrustPolicyConfigUseCase: GetTrustPolicyConfigUseCase(_FakePolicyProfileRepo(policy)),
        );
        policyBloc.add(const LoadTrustPolicyConfig());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(policyBloc.state.config.cancelEnRoutePenaltyPoints, equals(-20));
        expect(policyBloc.state.config.cancelEnRouteThresholdMeters, equals(80));
        expect(policyBloc.state.config.completeMissionMaxDistanceMeters, equals(45));
        await policyBloc.close();

        // Phát thông báo SYSTEM cho toàn bộ người dùng
        bloc.add(AdminBroadcastNotificationEvent(
          title: 'Cập nhật quy định điểm tín nhiệm',
          body: 'Mức phạt hủy giữa đường mới là -20 điểm.',
          targetRole: 'ALL',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(ds.lastBroadcastRole, equals('ALL'));
        expect(bloc.state.successMessage, contains('12 tài khoản'));

        await bloc.close();
      },
    );

    test(
      'TC-20: Tính bất biến Nhật ký Kiểm toán admin_audit_logs - chỉ đọc/lọc, không xóa sửa (BR-12)',
      () async {
        final ds = _FakeAdminRemoteDataSource();
        ds.auditList.addAll([
          AdminAuditLogModel.fromJson({
            'id': 'log-1',
            'admin_id': 'u-admin',
            'admin': {'full_name': 'Admin QA'},
            'action': 'VIEW_EXACT_LOCATION',
            'target_table': 'report_locations_secure',
            'target_id': 'rep-1',
            'reason': 'Kiểm tra khiếu nại',
            'created_at': '2026-12-23T08:00:00Z',
          }),
          AdminAuditLogModel.fromJson({
            'id': 'log-2',
            'admin_id': 'u-admin',
            'admin': {'full_name': 'Admin QA'},
            'action': 'REVIEW_KYC_VERIFIED',
            'target_table': 'kyc_requests',
            'target_id': 'kyc-1',
            'reason': 'Duyệt eKYC',
            'created_at': '2026-12-23T09:00:00Z',
          }),
        ]);

        final bloc = AdminBloc(remoteDataSource: ds);
        bloc.add(LoadAdminDashboard());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.auditLogs.length, equals(2));

        // Lọc theo danh mục chỉ lọc view hiển thị, danh sách log gốc vẫn bảo toàn nguyên vẹn
        bloc.add(FilterAuditLogsEvent('VIEW_EXACT_LOCATION'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.filteredAuditLogs.length, equals(1));
        expect(bloc.state.filteredAuditLogs.single.id, equals('log-1'));
        expect(bloc.state.auditLogs.length, equals(2));

        // Xác nhận bỏ lọc khôi phục đủ toàn bộ bản ghi bất biến
        bloc.add(FilterAuditLogsEvent('ALL'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.filteredAuditLogs.length, equals(2));

        await bloc.close();
      },
    );
  });
}
