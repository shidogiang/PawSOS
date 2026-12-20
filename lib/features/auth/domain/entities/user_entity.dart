class UserEntity {
  final String id;
  final String fullName;
  final String phoneNumber;
  final String? avatarUrl;
  final int trustScore;
  final bool isKycVerified;
  final String role;
  final String kycStatus;
  final String accountStatus;
  final DateTime? suspendedUntil;
  final DateTime createdAt; 

  UserEntity({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
    this.avatarUrl,
    required this.trustScore,
    required this.isKycVerified,
    this.role = 'reporter',
    this.kycStatus = 'unverified',
    this.accountStatus = 'active',
    this.suspendedUntil,
    required this.createdAt, 
  });

  bool get isAdmin => role == 'admin';
}