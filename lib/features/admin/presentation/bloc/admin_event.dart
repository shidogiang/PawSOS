import 'package:equatable/equatable.dart';

abstract class AdminEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class LoadAdminDashboard extends AdminEvent {
  final String? kycStatusFilter;
  final String? reportStatusFilter;
  final String? disputeStatusFilter;
  final String? userRoleFilter;
  final String? userStatusFilter;
  final String? userSearchQuery;

  LoadAdminDashboard({
    this.kycStatusFilter,
    this.reportStatusFilter,
    this.disputeStatusFilter,
    this.userRoleFilter,
    this.userStatusFilter,
    this.userSearchQuery,
  });

  @override
  List<Object?> get props => [
        kycStatusFilter,
        reportStatusFilter,
        disputeStatusFilter,
        userRoleFilter,
        userStatusFilter,
        userSearchQuery,
      ];
}

class ReviewKycEvent extends AdminEvent {
  final String requestId;
  final String decision; // 'verified' | 'rejected'
  final String? rejectionReason;

  ReviewKycEvent({
    required this.requestId,
    required this.decision,
    this.rejectionReason,
  });

  @override
  List<Object?> get props => [requestId, decision, rejectionReason];
}

class UnlockExactLocationEvent extends AdminEvent {
  final String reportId;
  final String reason;

  UnlockExactLocationEvent({
    required this.reportId,
    required this.reason,
  });

  @override
  List<Object?> get props => [reportId, reason];
}

class AdminUpdateReportStatusEvent extends AdminEvent {
  final String reportId;
  final String newStatus;
  final String? adminNote;

  AdminUpdateReportStatusEvent({
    required this.reportId,
    required this.newStatus,
    this.adminNote,
  });

  @override
  List<Object?> get props => [reportId, newStatus, adminNote];
}

class AdminDeleteReportEvent extends AdminEvent {
  final String reportId;
  final String reason;

  AdminDeleteReportEvent({
    required this.reportId,
    required this.reason,
  });

  @override
  List<Object?> get props => [reportId, reason];
}

class ResolveDisputeEvent extends AdminEvent {
  final String disputeId;
  final String decision; // 'CONFIRMED_VIOLATION' | 'DISMISSED'
  final String resolutionNote;
  final bool markReportFake;

  ResolveDisputeEvent({
    required this.disputeId,
    required this.decision,
    required this.resolutionNote,
    this.markReportFake = false,
  });

  @override
  List<Object?> get props => [disputeId, decision, resolutionNote, markReportFake];
}

class ApplyUserPenaltyEvent extends AdminEvent {
  final String userId;
  final String actionType;
  final int pointsDelta;
  final String reason;
  final String? relatedReportId;
  final int? suspendDays;

  ApplyUserPenaltyEvent({
    required this.userId,
    required this.actionType,
    required this.pointsDelta,
    required this.reason,
    this.relatedReportId,
    this.suspendDays,
  });

  @override
  List<Object?> get props => [
        userId,
        actionType,
        pointsDelta,
        reason,
        relatedReportId,
        suspendDays,
      ];
}

class AdminUpdateUserRoleEvent extends AdminEvent {
  final String userId;
  final String newRole;
  final String reason;

  AdminUpdateUserRoleEvent({
    required this.userId,
    required this.newRole,
    required this.reason,
  });

  @override
  List<Object?> get props => [userId, newRole, reason];
}

class AdminSendDirectNotificationEvent extends AdminEvent {
  final String userId;
  final String title;
  final String body;

  AdminSendDirectNotificationEvent({
    required this.userId,
    required this.title,
    required this.body,
  });

  @override
  List<Object?> get props => [userId, title, body];
}

class VerifyAdoptionEvent extends AdminEvent {
  final String trackingId;
  final bool isApproved;
  final String adminNote;

  VerifyAdoptionEvent({
    required this.trackingId,
    required this.isApproved,
    required this.adminNote,
  });

  @override
  List<Object?> get props => [trackingId, isApproved, adminNote];
}

class TriggerOverdueAdoptionScanEvent extends AdminEvent {}

class AdminBroadcastNotificationEvent extends AdminEvent {
  final String title;
  final String body;
  final String targetRole;

  AdminBroadcastNotificationEvent({
    required this.title,
    required this.body,
    required this.targetRole,
  });

  @override
  List<Object?> get props => [title, body, targetRole];
}

class AdminCreateInviteCodeEvent extends AdminEvent {
  final String code;
  final int maxUses;
  final int? expiresDays;
  final String? note;

  AdminCreateInviteCodeEvent({
    required this.code,
    required this.maxUses,
    this.expiresDays,
    this.note,
  });

  @override
  List<Object?> get props => [code, maxUses, expiresDays, note];
}

class AdminRevokeInviteCodeEvent extends AdminEvent {
  final String codeId;

  AdminRevokeInviteCodeEvent(this.codeId);

  @override
  List<Object?> get props => [codeId];
}

class AdminUpdateSystemSettingEvent extends AdminEvent {
  final String key;
  final String value;
  final String reason;

  AdminUpdateSystemSettingEvent({
    required this.key,
    required this.value,
    required this.reason,
  });

  @override
  List<Object?> get props => [key, value, reason];
}

class FilterAuditLogsEvent extends AdminEvent {
  final String category;
  FilterAuditLogsEvent(this.category);

  @override
  List<Object?> get props => [category];
}

class ClearAdminFeedbackEvent extends AdminEvent {}
