import 'package:equatable/equatable.dart';

class TrustHistoryModel extends Equatable {
  final String id;
  final String? adminId;
  final String? relatedReportId;
  final String actionType;
  final int pointsDelta;
  final String reason;
  final DateTime? expiresAt;
  final DateTime createdAt;

  const TrustHistoryModel({
    required this.id,
    this.adminId,
    this.relatedReportId,
    required this.actionType,
    required this.pointsDelta,
    required this.reason,
    this.expiresAt,
    required this.createdAt,
  });

  bool get isAutoSystem => adminId == null;
  bool get isBonus => pointsDelta > 0;
  bool get isDeduction => pointsDelta < 0;

  factory TrustHistoryModel.fromJson(Map<String, dynamic> json) {
    return TrustHistoryModel(
      id: json['id']?.toString() ?? '',
      adminId: json['admin_id']?.toString(),
      relatedReportId: json['related_report_id']?.toString(),
      actionType: json['action_type']?.toString() ?? 'WARNING',
      pointsDelta: (json['points_delta'] as num?)?.toInt() ?? 0,
      reason: json['reason']?.toString() ?? '',
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        adminId,
        relatedReportId,
        actionType,
        pointsDelta,
        reason,
        expiresAt,
        createdAt,
      ];
}
