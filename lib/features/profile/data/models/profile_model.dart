class ProfileModel {
  final String displayName;
  final String phoneNumber;
  final String? avatarUrl;
  final String joinDate;
  final int trustScore;
  final int rescuedCount;
  final int reportedCount;
  final int adoptedCount;
  final String role; // guest, reporter, rescuer, admin
  final String kycStatus; // unverified, pending, verified, rejected
  final bool isKycVerified;
  final String accountStatus; // active, suspended, banned
  final DateTime? suspendedUntil;
  final String? latestKycRejectionReason;

  ProfileModel({
    required this.displayName,
    required this.phoneNumber,
    this.avatarUrl,
    required this.joinDate,
    required this.trustScore,
    required this.rescuedCount,
    required this.reportedCount,
    required this.adoptedCount,
    this.role = 'reporter',
    this.kycStatus = 'unverified',
    this.isKycVerified = false,
    this.accountStatus = 'active',
    this.suspendedUntil,
    this.latestKycRejectionReason,
  });
}
