import 'package:equatable/equatable.dart';
import 'package:paw_sos/features/adoption/data/models/adoption_tracking_model.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';

enum AdoptionActionStatus {
  idle,
  loadingList,
  submittingPhoto,
  photoSubmitted,
  overduePenaltyTriggered,
  error,
}

/// State thống nhất cho AdoptionBloc (Sửa lỗi 6):
/// Luôn giữ nguyên danh sách trackings và stat cards (rescuedCount, reportedCount)
/// khi đang tải lại, đang nộp ảnh hoặc gặp lỗi — không bao giờ reset về 0 hay làm trắng danh sách.
class AdoptionState extends Equatable {
  final List<AdoptionTrackingModel> trackings;
  final List<AnimalReportModel> otherRescues;
  final int rescuedCount;
  final int reportedCount;
  final bool hasLoadedOnce;
  final AdoptionActionStatus actionStatus;
  final int actionNonce;
  final String? message;
  final String? submittingTrackingId;
  final Duration serverTimeOffset;

  const AdoptionState({
    this.trackings = const [],
    this.otherRescues = const [],
    this.rescuedCount = 0,
    this.reportedCount = 0,
    this.hasLoadedOnce = false,
    this.actionStatus = AdoptionActionStatus.idle,
    this.actionNonce = 0,
    this.message,
    this.submittingTrackingId,
    this.serverTimeOffset = Duration.zero,
  });

  bool get isLoadingList => actionStatus == AdoptionActionStatus.loadingList;
  bool get isSubmittingPhoto => actionStatus == AdoptionActionStatus.submittingPhoto;

  AdoptionState copyWith({
    List<AdoptionTrackingModel>? trackings,
    List<AnimalReportModel>? otherRescues,
    int? rescuedCount,
    int? reportedCount,
    bool? hasLoadedOnce,
    AdoptionActionStatus? actionStatus,
    int? actionNonce,
    String? message,
    bool clearMessage = false,
    String? submittingTrackingId,
    bool clearSubmittingTrackingId = false,
    Duration? serverTimeOffset,
  }) {
    return AdoptionState(
      trackings: trackings ?? this.trackings,
      otherRescues: otherRescues ?? this.otherRescues,
      rescuedCount: rescuedCount ?? this.rescuedCount,
      reportedCount: reportedCount ?? this.reportedCount,
      hasLoadedOnce: hasLoadedOnce ?? this.hasLoadedOnce,
      actionStatus: actionStatus ?? this.actionStatus,
      actionNonce: actionNonce ?? this.actionNonce,
      message: clearMessage ? null : (message ?? this.message),
      submittingTrackingId: clearSubmittingTrackingId
          ? null
          : (submittingTrackingId ?? this.submittingTrackingId),
      serverTimeOffset: serverTimeOffset ?? this.serverTimeOffset,
    );
  }

  @override
  List<Object?> get props => [
        trackings,
        otherRescues,
        rescuedCount,
        reportedCount,
        hasLoadedOnce,
        actionStatus,
        actionNonce,
        message,
        submittingTrackingId,
        serverTimeOffset,
      ];
}
