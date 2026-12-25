import 'package:equatable/equatable.dart';
import 'package:latlong2/latlong.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';

enum RescueActionStatus {
  idle,
  loadingRadar,
  accepting,
  accepted,
  completing,
  completed,
  canceling,
  canceled,
  error,
}

/// State thống nhất cho RescueBloc (Sửa lỗi 6):
/// Luôn giữ nguyên `reports` và `ongoingMission` kể cả khi xảy ra lỗi hoặc đang thực hiện
/// các thao tác nhận/hủy/hoàn tất ca — tránh làm Home & Radar tự biến thành danh sách rỗng.
class RescueState extends Equatable {
  final List<AnimalReportModel> reports;
  final AnimalReportModel? ongoingMission;
  final RescueActionStatus actionStatus;
  final int actionNonce;
  final String? actionMessage;
  final String? lastActionReportId;
  final CancelMissionResult? lastCancelResult;
  final Map<String, LatLng> missionStartLocations;

  const RescueState({
    this.reports = const [],
    this.ongoingMission,
    this.actionStatus = RescueActionStatus.idle,
    this.actionNonce = 0,
    this.actionMessage,
    this.lastActionReportId,
    this.lastCancelResult,
    this.missionStartLocations = const {},
  });

  bool get isLoadingRadar => actionStatus == RescueActionStatus.loadingRadar;
  bool get isAccepting => actionStatus == RescueActionStatus.accepting;
  bool get isCompleting => actionStatus == RescueActionStatus.completing;
  bool get isCanceling => actionStatus == RescueActionStatus.canceling;

  RescueState copyWith({
    List<AnimalReportModel>? reports,
    AnimalReportModel? ongoingMission,
    bool clearOngoingMission = false,
    RescueActionStatus? actionStatus,
    int? actionNonce,
    String? actionMessage,
    bool clearActionMessage = false,
    String? lastActionReportId,
    CancelMissionResult? lastCancelResult,
    bool clearLastCancelResult = false,
    Map<String, LatLng>? missionStartLocations,
  }) {
    return RescueState(
      reports: reports ?? this.reports,
      ongoingMission: clearOngoingMission ? null : (ongoingMission ?? this.ongoingMission),
      actionStatus: actionStatus ?? this.actionStatus,
      actionNonce: actionNonce ?? this.actionNonce,
      actionMessage: clearActionMessage ? null : (actionMessage ?? this.actionMessage),
      lastActionReportId: lastActionReportId ?? this.lastActionReportId,
      lastCancelResult: clearLastCancelResult ? null : (lastCancelResult ?? this.lastCancelResult),
      missionStartLocations: missionStartLocations ?? this.missionStartLocations,
    );
  }

  @override
  List<Object?> get props => [
        reports,
        ongoingMission,
        actionStatus,
        actionNonce,
        actionMessage,
        lastActionReportId,
        lastCancelResult,
        missionStartLocations,
      ];
}
