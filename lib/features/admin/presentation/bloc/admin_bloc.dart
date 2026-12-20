import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import '../../data/models/admin_models.dart';
import 'admin_event.dart';
import 'admin_state.dart';

class AdminBloc extends Bloc<AdminEvent, AdminState> {
  final AdminRemoteDataSource remoteDataSource;

  AdminBloc({required this.remoteDataSource}) : super(const AdminState()) {
    on<LoadAdminDashboard>(_onLoadAdminDashboard);
    on<ReviewKycEvent>(_onReviewKyc);
    on<UnlockExactLocationEvent>(_onUnlockExactLocation);
    on<AdminUpdateReportStatusEvent>(_onUpdateReportStatus);
    on<AdminDeleteReportEvent>(_onDeleteReport);
    on<ResolveDisputeEvent>(_onResolveDispute);
    on<ApplyUserPenaltyEvent>(_onApplyUserPenalty);
    on<AdminUpdateUserRoleEvent>(_onUpdateUserRole);
    on<AdminSendDirectNotificationEvent>(_onSendDirectNotification);
    on<VerifyAdoptionEvent>(_onVerifyAdoption);
    on<TriggerOverdueAdoptionScanEvent>(_onTriggerOverdueScan);
    on<AdminBroadcastNotificationEvent>(_onBroadcastNotification);
    on<AdminCreateInviteCodeEvent>(_onCreateInviteCode);
    on<AdminRevokeInviteCodeEvent>(_onRevokeInviteCode);
    on<AdminUpdateSystemSettingEvent>(_onUpdateSystemSetting);
    on<FilterAuditLogsEvent>((event, emit) {
      emit(state.copyWith(auditCategoryFilter: event.category));
    });
    on<ClearAdminFeedbackEvent>((event, emit) {
      emit(state.copyWith(clearMessages: true));
    });
  }

  Future<void> _onLoadAdminDashboard(
    LoadAdminDashboard event,
    Emitter<AdminState> emit,
  ) async {
    final kycFilter = event.kycStatusFilter ?? state.kycStatusFilter;
    final reportFilter = event.reportStatusFilter ?? state.reportStatusFilter;
    final disputeFilter = event.disputeStatusFilter ?? state.disputeStatusFilter;
    final roleFilter = event.userRoleFilter ?? state.userRoleFilter;
    final statusFilter = event.userStatusFilter ?? state.userStatusFilter;
    final searchQuery = event.userSearchQuery ?? state.userSearchQuery;

    emit(state.copyWith(
      isLoading: true,
      kycStatusFilter: kycFilter,
      reportStatusFilter: reportFilter,
      disputeStatusFilter: disputeFilter,
      userRoleFilter: roleFilter,
      userStatusFilter: statusFilter,
      userSearchQuery: searchQuery,
      clearMessages: true,
    ));

    try {
      final isAdmin = await remoteDataSource.checkIsAdmin();
      final stats = await remoteDataSource.getDashboardStats();
      final kycRequests = await remoteDataSource.getKycRequests(statusFilter: kycFilter);
      final reports = await remoteDataSource.getAllReports(statusFilter: reportFilter);
      final disputes = await remoteDataSource.getDisputes(statusFilter: disputeFilter);
      final users = await remoteDataSource.getAllUsers(
        roleFilter: roleFilter,
        statusFilter: statusFilter,
        searchQuery: searchQuery,
      );
      final adoptions = await remoteDataSource.getAdoptionTrackings();
      final auditLogs = await remoteDataSource.getAuditLogs();
      final inviteCodes = await remoteDataSource.getInviteCodes();
      final systemSettings = await remoteDataSource.getSystemSettings();

      emit(state.copyWith(
        isLoading: false,
        isAdminAuthorized: isAdmin,
        stats: stats,
        kycRequests: kycRequests,
        reports: reports,
        disputes: disputes,
        users: users,
        adoptions: adoptions,
        auditLogs: auditLogs,
        inviteCodes: inviteCodes,
        systemSettings: systemSettings,
        clearMessages: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        errorMessage: 'Lỗi đồng bộ dữ liệu Admin: ${_clean(e)}',
      ));
    }
  }

  Future<void> _onReviewKyc(ReviewKycEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      final ok = await remoteDataSource.reviewKyc(
        requestId: event.requestId,
        decision: event.decision,
        rejectionReason: event.rejectionReason,
      );
      if (!ok) {
        throw Exception('Hồ sơ KYC không ở trạng thái chờ duyệt hoặc bạn chưa có quyền Admin.');
      }
      final kycRequests = await remoteDataSource.getKycRequests(statusFilter: state.kycStatusFilter);
      final users = await remoteDataSource.getAllUsers(
        roleFilter: state.userRoleFilter,
        statusFilter: state.userStatusFilter,
        searchQuery: state.userSearchQuery,
      );
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        kycRequests: kycRequests,
        users: users,
        stats: stats,
        auditLogs: auditLogs,
        successMessage: event.decision == 'verified'
            ? 'Đã duyệt KYC thành công! Người dùng đã được nâng cấp thành Hiệp sĩ & ghi Audit Log.'
            : 'Đã từ chối hồ sơ KYC và gửi thông báo lý do cho người dùng.',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi duyệt KYC: ${_clean(e)}'));
    }
  }

  Future<void> _onUnlockExactLocation(UnlockExactLocationEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      final exactLoc = await remoteDataSource.unlockExactLocation(
        reportId: event.reportId,
        reason: event.reason,
      );
      final updatedMap = Map<String, ExactLocationResult>.from(state.unlockedLocations);
      updatedMap[event.reportId] = exactLoc;
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        unlockedLocations: updatedMap,
        auditLogs: auditLogs,
        successMessage:
            'Đã mở khóa tọa độ thật (${exactLoc.exactLat.toStringAsFixed(6)}, ${exactLoc.exactLng.toStringAsFixed(6)}) & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Không thể mở két sắt GPS: ${_clean(e)}'));
    }
  }

  Future<void> _onUpdateReportStatus(AdminUpdateReportStatusEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.updateReportStatus(
        reportId: event.reportId,
        newStatus: event.newStatus,
        adminNote: event.adminNote,
      );
      final reports = await remoteDataSource.getAllReports(statusFilter: state.reportStatusFilter);
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        reports: reports,
        stats: stats,
        auditLogs: auditLogs,
        successMessage: 'Đã cập nhật trạng thái báo cáo sang ${event.newStatus} & ghi Audit Log.',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi cập nhật trạng thái SOS: ${_clean(e)}'));
    }
  }

  Future<void> _onDeleteReport(AdminDeleteReportEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.deleteReport(reportId: event.reportId, reason: event.reason);
      final reports = await remoteDataSource.getAllReports(statusFilter: state.reportStatusFilter);
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        reports: reports,
        stats: stats,
        auditLogs: auditLogs,
        successMessage: 'Đã xóa ca báo cáo Spam/Vi phạm & ghi lưu trữ vào Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi xóa báo cáo: ${_clean(e)}'));
    }
  }

  Future<void> _onResolveDispute(ResolveDisputeEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.resolveDispute(
        disputeId: event.disputeId,
        decision: event.decision,
        resolutionNote: event.resolutionNote,
        markReportFake: event.markReportFake,
      );
      final disputes = await remoteDataSource.getDisputes(statusFilter: state.disputeStatusFilter);
      final reports = await remoteDataSource.getAllReports(statusFilter: state.reportStatusFilter);
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        disputes: disputes,
        reports: reports,
        stats: stats,
        auditLogs: auditLogs,
        successMessage: event.decision == 'CONFIRMED_VIOLATION'
            ? 'Đã xác nhận vi phạm${event.markReportFake ? ' & đánh dấu FAKE_REPORT' : ''}! Đã ghi Audit Log.'
            : 'Đã bác bỏ khiếu nại & ghi Audit Log.',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi xử lý khiếu nại: ${_clean(e)}'));
    }
  }

  Future<void> _onApplyUserPenalty(ApplyUserPenaltyEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.applyPenalty(
        userId: event.userId,
        actionType: event.actionType,
        pointsDelta: event.pointsDelta,
        reason: event.reason,
        relatedReportId: event.relatedReportId,
        suspendDays: event.suspendDays,
      );
      final users = await remoteDataSource.getAllUsers(
        roleFilter: state.userRoleFilter,
        statusFilter: state.userStatusFilter,
        searchQuery: state.userSearchQuery,
      );
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        users: users,
        stats: stats,
        auditLogs: auditLogs,
        successMessage:
            'Đã áp dụng chế tài ${event.actionType} (${event.pointsDelta >= 0 ? '+${event.pointsDelta}' : event.pointsDelta} điểm) & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi áp dụng chế tài: ${_clean(e)}'));
    }
  }

  Future<void> _onUpdateUserRole(AdminUpdateUserRoleEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.updateUserRole(
        userId: event.userId,
        newRole: event.newRole,
        reason: event.reason,
      );
      final users = await remoteDataSource.getAllUsers(
        roleFilter: state.userRoleFilter,
        statusFilter: state.userStatusFilter,
        searchQuery: state.userSearchQuery,
      );
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        users: users,
        stats: stats,
        auditLogs: auditLogs,
        successMessage: 'Đã cập nhật vai trò người dùng thành ${event.newRole.toUpperCase()} & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi đổi vai trò: ${_clean(e)}'));
    }
  }

  Future<void> _onSendDirectNotification(
    AdminSendDirectNotificationEvent event,
    Emitter<AdminState> emit,
  ) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.sendDirectNotification(
        userId: event.userId,
        title: event.title,
        body: event.body,
      );
      emit(state.copyWith(
        isSubmittingAction: false,
        successMessage: 'Đã gửi thông báo trực tiếp tới người dùng!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi gửi thông báo: ${_clean(e)}'));
    }
  }

  Future<void> _onVerifyAdoption(VerifyAdoptionEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.verifyAdoptionTracking(
        trackingId: event.trackingId,
        isApproved: event.isApproved,
        adminNote: event.adminNote,
      );
      final adoptions = await remoteDataSource.getAdoptionTrackings();
      final stats = await remoteDataSource.getDashboardStats();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        adoptions: adoptions,
        stats: stats,
        auditLogs: auditLogs,
        successMessage: event.isApproved
            ? 'Đã xác nhận hậu kiểm nhận nuôi thành công & ghi Audit Log!'
            : 'Đã đánh dấu hồ sơ nhận nuôi KHÔNG ĐẠT (FAILED) & ghi Audit Log.',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi hậu kiểm nhận nuôi: ${_clean(e)}'));
    }
  }

  Future<void> _onTriggerOverdueScan(TriggerOverdueAdoptionScanEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      final res = await remoteDataSource.triggerAutoOverdueScan();
      final weeks = (res['newly_penalized_weeks'] as num?)?.toInt() ?? 0;
      final points = (res['total_deducted_points'] as num?)?.toInt() ?? 0;

      final adoptions = await remoteDataSource.getAdoptionTrackings();
      final users = await remoteDataSource.getAllUsers(
        roleFilter: state.userRoleFilter,
        statusFilter: state.userStatusFilter,
        searchQuery: state.userSearchQuery,
      );
      final stats = await remoteDataSource.getDashboardStats();

      emit(state.copyWith(
        isSubmittingAction: false,
        adoptions: adoptions,
        users: users,
        stats: stats,
        successMessage: weeks > 0
            ? 'Đã quét quá hạn: Phát hiện $weeks tuần trễ hạn và tự động trừ tổng -$points điểm tín nhiệm!'
            : 'Đã quét xong theo giờ Server: Không có tuần trễ hạn mới nào phát sinh.',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi quét quá hạn tự động: ${_clean(e)}'));
    }
  }

  Future<void> _onBroadcastNotification(AdminBroadcastNotificationEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      final sentCount = await remoteDataSource.broadcastNotification(
        title: event.title,
        body: event.body,
        targetRole: event.targetRole,
      );
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        auditLogs: auditLogs,
        successMessage: 'Đã phát thông báo Realtime tới $sentCount tài khoản (${event.targetRole}) & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi phát thông báo: ${_clean(e)}'));
    }
  }

  Future<void> _onCreateInviteCode(AdminCreateInviteCodeEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.createInviteCode(
        code: event.code,
        maxUses: event.maxUses,
        expiresDays: event.expiresDays,
        note: event.note,
      );
      final inviteCodes = await remoteDataSource.getInviteCodes();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        inviteCodes: inviteCodes,
        auditLogs: auditLogs,
        successMessage: 'Đã tạo mã mời Admin "${event.code.toUpperCase()}" & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi tạo mã mời: ${_clean(e)}'));
    }
  }

  Future<void> _onRevokeInviteCode(AdminRevokeInviteCodeEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.revokeInviteCode(event.codeId);
      final inviteCodes = await remoteDataSource.getInviteCodes();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        inviteCodes: inviteCodes,
        auditLogs: auditLogs,
        successMessage: 'Đã thu hồi mã mời Admin & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi thu hồi mã mời: ${_clean(e)}'));
    }
  }

  Future<void> _onUpdateSystemSetting(AdminUpdateSystemSettingEvent event, Emitter<AdminState> emit) async {
    emit(state.copyWith(isSubmittingAction: true, clearMessages: true));
    try {
      await remoteDataSource.updateSystemSetting(
        key: event.key,
        value: event.value,
        reason: event.reason,
      );
      final systemSettings = await remoteDataSource.getSystemSettings();
      final auditLogs = await remoteDataSource.getAuditLogs();

      emit(state.copyWith(
        isSubmittingAction: false,
        systemSettings: systemSettings,
        auditLogs: auditLogs,
        successMessage: 'Đã cập nhật tham số hệ thống "${event.key}" = "${event.value}" & ghi Audit Log!',
      ));
    } catch (e) {
      emit(state.copyWith(isSubmittingAction: false, errorMessage: 'Lỗi cập nhật cấu hình: ${_clean(e)}'));
    }
  }

  String _clean(Object e) => e.toString().replaceAll('Exception: ', '').trim();
}
