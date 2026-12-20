import 'package:equatable/equatable.dart';

abstract class ProfileState extends Equatable {
  @override
  List<Object?> get props => [];
}

class ProfileLoading extends ProfileState {}

class ProfileLoaded extends ProfileState {
  final String displayName;
  final String phoneNumber;
  final String? avatarUrl;
  final String joinDate;
  final int trustScore;
  final int rescuedCount;
  final int reportedCount;
  final int adoptedCount;
  final String role;
  final String kycStatus;
  final bool isKycVerified;
  final String accountStatus;
  final DateTime? suspendedUntil;
  final String? latestKycRejectionReason;
  final bool isUploadingAvatar;
  final String? feedbackMessage;
  final bool isFeedbackError;

  ProfileLoaded({
    required this.displayName,
    required this.phoneNumber,
    this.avatarUrl,
    required this.joinDate,
    required this.trustScore,
    required this.rescuedCount,
    required this.reportedCount,
    required this.adoptedCount,
    required this.role,
    required this.kycStatus,
    required this.isKycVerified,
    required this.accountStatus,
    this.suspendedUntil,
    this.latestKycRejectionReason,
    this.isUploadingAvatar = false,
    this.feedbackMessage,
    this.isFeedbackError = false,
  });

  bool get isAdmin => role == 'admin';
  bool get isRescuer => role == 'rescuer' || role == 'admin';

  ProfileLoaded copyWith({
    String? displayName,
    String? avatarUrl,
    bool? isUploadingAvatar,
    String? feedbackMessage,
    bool? isFeedbackError,
    bool clearFeedback = false,
  }) {
    return ProfileLoaded(
      displayName: displayName ?? this.displayName,
      phoneNumber: phoneNumber,
      avatarUrl: avatarUrl ?? this.avatarUrl,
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
      latestKycRejectionReason: latestKycRejectionReason,
      isUploadingAvatar: isUploadingAvatar ?? this.isUploadingAvatar,
      feedbackMessage: clearFeedback ? null : (feedbackMessage ?? this.feedbackMessage),
      isFeedbackError: clearFeedback ? false : (isFeedbackError ?? this.isFeedbackError),
    );
  }

  @override
  List<Object?> get props => [
        displayName,
        phoneNumber,
        avatarUrl,
        joinDate,
        trustScore,
        rescuedCount,
        reportedCount,
        adoptedCount,
        role,
        kycStatus,
        isKycVerified,
        accountStatus,
        suspendedUntil,
        latestKycRejectionReason,
        isUploadingAvatar,
        feedbackMessage,
        isFeedbackError,
      ];
}

class ProfileError extends ProfileState {
  final String message;
  ProfileError(this.message);
  @override
  List<Object?> get props => [message];
}
