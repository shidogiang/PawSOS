import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

class UserDisputeItem {
  final String id;
  final String reportId;
  final String reportAnimalType;
  final String disputeType;
  final String evidenceDescription;
  final String? evidenceImageUrl;
  final String status; // PENDING, CONFIRMED_VIOLATION, DISMISSED
  final String? resolutionNote;
  final DateTime createdAt;

  const UserDisputeItem({
    required this.id,
    required this.reportId,
    required this.reportAnimalType,
    required this.disputeType,
    required this.evidenceDescription,
    this.evidenceImageUrl,
    required this.status,
    this.resolutionNote,
    required this.createdAt,
  });

  factory UserDisputeItem.fromJson(Map<String, dynamic> json) {
    final reportMap = json['animal_reports'] is Map<String, dynamic>
        ? json['animal_reports'] as Map<String, dynamic>
        : null;
    return UserDisputeItem(
      id: json['id']?.toString() ?? '',
      reportId: json['report_id']?.toString() ?? '',
      reportAnimalType: reportMap?['animal_type']?.toString() ?? 'Ca SOS',
      disputeType: json['dispute_type']?.toString() ?? 'FAKE_SOS',
      evidenceDescription: json['evidence_description']?.toString() ?? '',
      evidenceImageUrl: json['evidence_image_url']?.toString(),
      status: json['status']?.toString() ?? 'PENDING',
      resolutionNote: json['resolution_note']?.toString(),
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class UserPenaltyItem {
  final String id;
  final String? adminId;
  final String? relatedReportId;
  final String actionType;
  final int pointsDelta;
  final String reason;
  final DateTime? expiresAt;
  final DateTime createdAt;

  const UserPenaltyItem({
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

  factory UserPenaltyItem.fromJson(Map<String, dynamic> json) {
    return UserPenaltyItem(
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
}

class DisputeRemoteDataSource {
  final SupabaseClient supabaseClient;

  DisputeRemoteDataSource([SupabaseClient? client])
      : supabaseClient = client ?? Supabase.instance.client;

  Future<void> submitDispute({
    required String reportId,
    String? accusedUserId,
    required String disputeType,
    required String evidenceDescription,
    File? evidenceImageFile,
  }) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('Vui lòng đăng nhập trước khi gửi khiếu nại.');
    }

    String? uploadedImageUrl;
    if (evidenceImageFile != null) {
      final fileExt = evidenceImageFile.path.split('.').last;
      final fileName = 'disputes/${DateTime.now().millisecondsSinceEpoch}_$userId.$fileExt';
      await supabaseClient.storage
          .from('report_images')
          .upload(fileName, evidenceImageFile);
      uploadedImageUrl = supabaseClient.storage
          .from('report_images')
          .getPublicUrl(fileName);
    }

    await supabaseClient.from('report_disputes').insert({
      'report_id': reportId,
      'flagged_by': userId,
      'accused_user_id': (accusedUserId != null && accusedUserId.isNotEmpty)
          ? accusedUserId
          : null,
      'dispute_type': disputeType,
      'evidence_description': evidenceDescription.trim(),
      'evidence_image_url': uploadedImageUrl,
      'status': 'PENDING',
    });
  }

  Future<List<UserDisputeItem>> getMySubmittedDisputes() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await supabaseClient
        .from('report_disputes')
        .select('*, animal_reports(animal_type)')
        .eq('flagged_by', userId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((e) => UserDisputeItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<UserPenaltyItem>> getMyPenalties() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await supabaseClient
        .from('user_penalties')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((e) => UserPenaltyItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
