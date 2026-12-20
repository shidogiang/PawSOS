import 'package:paw_sos/core/config/app_config.dart';

class AdoptionTrackingModel {
  final String id;
  final String reportId;
  final String adopterId;
  final String? week1Image;
  final String? week2Image;
  final String? week3Image;
  final String? week4Image;
  final String trackingStatus; // IN_PROGRESS, COMPLETED, FAILED, OVERDUE
  final DateTime createdAt;
  final bool isOverdue;
  final bool verifiedByAdmin;
  final String? adminNote;
  final int overduePenaltyCount;
  final List<int> missedWeeks;

  String? petName;
  String? petImageUrl;

  AdoptionTrackingModel({
    required this.id,
    required this.reportId,
    required this.adopterId,
    this.week1Image,
    this.week2Image,
    this.week3Image,
    this.week4Image,
    required this.trackingStatus,
    required this.createdAt,
    this.isOverdue = false,
    this.verifiedByAdmin = false,
    this.adminNote,
    this.overduePenaltyCount = 0,
    this.missedWeeks = const [],
    this.petName,
    this.petImageUrl,
  });

  static bool _hasImage(String? url) => url != null && url.trim().isNotEmpty;

  bool get allFourWeeksSubmitted =>
      _hasImage(week1Image) &&
      _hasImage(week2Image) &&
      _hasImage(week3Image) &&
      _hasImage(week4Image);

  String? imageForWeek(int week) {
    switch (week) {
      case 1:
        return week1Image;
      case 2:
        return week2Image;
      case 3:
        return week3Image;
      case 4:
        return week4Image;
      default:
        return null;
    }
  }

  /// Tính số tuần thực sự đã trôi qua theo giờ Server (KHÔNG kẹp ở 4 để phát hiện hết hạn)
  int rawElapsedWeek({Duration serverOffset = Duration.zero}) {
    final nowUtc = DateTime.now().toUtc().add(serverOffset);
    final timePassed = nowUtc.difference(createdAt.toUtc());
    if (timePassed.isNegative) return 1;
    final stageMs = AppConfig.trackingStageDuration.inMilliseconds;
    return (timePassed.inMilliseconds ~/ stageMs) + 1;
  }

  int currentWeekWithOffset(Duration serverOffset) {
    final raw = rawElapsedWeek(serverOffset: serverOffset);
    if (raw < 1) return 1;
    if (raw > 4) return 4;
    return raw;
  }

  int get currentWeek => currentWeekWithOffset(Duration.zero);

  bool isExpired({Duration serverOffset = Duration.zero}) {
    if (trackingStatus == 'FAILED') return true;
    if (trackingStatus == 'COMPLETED' && allFourWeeksSubmitted) return false;
    return rawElapsedWeek(serverOffset: serverOffset) > 4 && !allFourWeeksSubmitted;
  }

  List<int> computeMissedWeeks({Duration serverOffset = Duration.zero}) {
    final raw = rawElapsedWeek(serverOffset: serverOffset);
    final set = <int>{...missedWeeks};
    final limit = (raw - 1) > 4 ? 4 : (raw - 1);
    for (int w = 1; w <= limit; w++) {
      if (!_hasImage(imageForWeek(w))) {
        set.add(w);
      }
    }
    final list = set.toList()..sort();
    return list;
  }

  bool isCurrentWeekSubmitted({Duration serverOffset = Duration.zero}) {
    final week = currentWeekWithOffset(serverOffset);
    return _hasImage(imageForWeek(week));
  }

  Duration timeUntilNextWeekWithOffset(Duration serverOffset) {
    final nowUtc = DateTime.now().toUtc().add(serverOffset);
    final timePassed = nowUtc.difference(createdAt.toUtc());
    final stageDuration = AppConfig.trackingStageDuration;
    final current = currentWeekWithOffset(serverOffset);
    final nextWeekTotalDuration = stageDuration * current;
    return nextWeekTotalDuration - timePassed;
  }

  Duration get timeUntilNextWeek => timeUntilNextWeekWithOffset(Duration.zero);

  /// Sửa Lỗi 7: Format countdown thông minh cho cả chế độ Demo (2 phút) lẫn chế độ thật (7 ngày)
  static String formatCountdown(Duration duration) {
    if (duration.isNegative || duration.inSeconds <= 0) {
      return '00:00';
    }
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;
    final seconds = duration.inSeconds % 60;

    if (days >= 1) {
      return '${days} ngày ${hours}g ${minutes.toString().padLeft(2, '0')}p';
    }
    if (duration.inHours >= 1) {
      return '${hours}g ${minutes.toString().padLeft(2, '0')}p ${seconds.toString().padLeft(2, '0')}s';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  factory AdoptionTrackingModel.fromJson(Map<String, dynamic> json) {
    final rawMissed = json['missed_weeks'];
    final parsedMissed = <int>[];
    if (rawMissed is List) {
      for (final item in rawMissed) {
        if (item is num) parsedMissed.add(item.toInt());
      }
    }

    return AdoptionTrackingModel(
      id: json['id']?.toString() ?? '',
      reportId: json['report_id']?.toString() ?? '',
      adopterId: json['adopter_id']?.toString() ?? '',
      week1Image: json['week_1_image']?.toString(),
      week2Image: json['week_2_image']?.toString(),
      week3Image: json['week_3_image']?.toString(),
      week4Image: json['week_4_image']?.toString(),
      trackingStatus: json['tracking_status']?.toString() ?? 'IN_PROGRESS',
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now().toUtc())
          : DateTime.now().toUtc(),
      isOverdue: json['is_overdue'] == true,
      verifiedByAdmin: json['verified_by_admin'] == true,
      adminNote: json['admin_note']?.toString(),
      overduePenaltyCount: (json['overdue_penalty_count'] as num?)?.toInt() ?? 0,
      missedWeeks: parsedMissed,
    );
  }
}
