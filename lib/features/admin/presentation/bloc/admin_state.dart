import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import '../../data/models/admin_models.dart';

class AdminState {
  final bool isLoading;
  final bool isSubmittingAction;
  final bool isAdminAuthorized;
  final AdminDashboardStats stats;
  final List<KycRequestAdminModel> kycRequests;
  final List<AnimalReportModel> reports;
  final Map<String, ExactLocationResult> unlockedLocations;
  final List<ReportDisputeAdminModel> disputes;
  final List<UserModel> users;
  final List<AdoptionAdminModel> adoptions;
  final List<AdminAuditLogModel> auditLogs;
  final List<AdminInviteCodeModel> inviteCodes;
  final List<SystemSettingModel> systemSettings;

  final String kycStatusFilter;
  final String reportStatusFilter;
  final String disputeStatusFilter;
  final String userRoleFilter;
  final String userStatusFilter;
  final String userSearchQuery;
  final String auditCategoryFilter;

  final String? successMessage;
  final String? errorMessage;

  const AdminState({
    this.isLoading = false,
    this.isSubmittingAction = false,
    this.isAdminAuthorized = true,
    this.stats = const AdminDashboardStats(),
    this.kycRequests = const [],
    this.reports = const [],
    this.unlockedLocations = const {},
    this.disputes = const [],
    this.users = const [],
    this.adoptions = const [],
    this.auditLogs = const [],
    this.inviteCodes = const [],
    this.systemSettings = const [],
    this.kycStatusFilter = 'ALL',
    this.reportStatusFilter = 'ALL',
    this.disputeStatusFilter = 'ALL',
    this.userRoleFilter = 'ALL',
    this.userStatusFilter = 'ALL',
    this.userSearchQuery = '',
    this.auditCategoryFilter = 'ALL',
    this.successMessage,
    this.errorMessage,
  });

  List<AdminAuditLogModel> get filteredAuditLogs {
    if (auditCategoryFilter == 'ALL') return auditLogs;
    return auditLogs
        .where((log) => log.action.toUpperCase().contains(auditCategoryFilter))
        .toList();
  }

  AdminState copyWith({
    bool? isLoading,
    bool? isSubmittingAction,
    bool? isAdminAuthorized,
    AdminDashboardStats? stats,
    List<KycRequestAdminModel>? kycRequests,
    List<AnimalReportModel>? reports,
    Map<String, ExactLocationResult>? unlockedLocations,
    List<ReportDisputeAdminModel>? disputes,
    List<UserModel>? users,
    List<AdoptionAdminModel>? adoptions,
    List<AdminAuditLogModel>? auditLogs,
    List<AdminInviteCodeModel>? inviteCodes,
    List<SystemSettingModel>? systemSettings,
    String? kycStatusFilter,
    String? reportStatusFilter,
    String? disputeStatusFilter,
    String? userRoleFilter,
    String? userStatusFilter,
    String? userSearchQuery,
    String? auditCategoryFilter,
    String? successMessage,
    String? errorMessage,
    bool clearMessages = false,
  }) {
    return AdminState(
      isLoading: isLoading ?? this.isLoading,
      isSubmittingAction: isSubmittingAction ?? this.isSubmittingAction,
      isAdminAuthorized: isAdminAuthorized ?? this.isAdminAuthorized,
      stats: stats ?? this.stats,
      kycRequests: kycRequests ?? this.kycRequests,
      reports: reports ?? this.reports,
      unlockedLocations: unlockedLocations ?? this.unlockedLocations,
      disputes: disputes ?? this.disputes,
      users: users ?? this.users,
      adoptions: adoptions ?? this.adoptions,
      auditLogs: auditLogs ?? this.auditLogs,
      inviteCodes: inviteCodes ?? this.inviteCodes,
      systemSettings: systemSettings ?? this.systemSettings,
      kycStatusFilter: kycStatusFilter ?? this.kycStatusFilter,
      reportStatusFilter: reportStatusFilter ?? this.reportStatusFilter,
      disputeStatusFilter: disputeStatusFilter ?? this.disputeStatusFilter,
      userRoleFilter: userRoleFilter ?? this.userRoleFilter,
      userStatusFilter: userStatusFilter ?? this.userStatusFilter,
      userSearchQuery: userSearchQuery ?? this.userSearchQuery,
      auditCategoryFilter: auditCategoryFilter ?? this.auditCategoryFilter,
      successMessage: clearMessages ? null : (successMessage ?? this.successMessage),
      errorMessage: clearMessages ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
