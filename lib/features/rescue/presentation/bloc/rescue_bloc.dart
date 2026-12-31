import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';
import 'rescue_event.dart';
import 'rescue_state.dart';

import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_radar_reports_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/accept_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_ongoing_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/complete_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/cancel_mission_usecase.dart';

class RescueBloc extends Bloc<RescueEvent, RescueState> {
  final GetRadarReportsUseCase getRadarReportsUseCase;
  final AcceptMissionUseCase acceptMissionUseCase;
  final CheckOngoingMissionUseCase checkOngoingMissionUseCase;
  final CompleteMissionUseCase completeMissionUseCase;
  final CancelMissionUseCase cancelMissionUseCase;

  RescueBloc({
    required this.getRadarReportsUseCase,
    required this.acceptMissionUseCase,
    required this.checkOngoingMissionUseCase,
    required this.completeMissionUseCase,
    required this.cancelMissionUseCase,
  }) : super(const RescueState()) {
    on<LoadRadarReports>((event, emit) async {
      // Giữ nguyên danh sách hiện tại trong lúc làm mới để tránh nháy rỗng UI
      emit(state.copyWith(
        actionStatus: RescueActionStatus.loadingRadar,
        clearActionMessage: true,
      ));
      try {
        final results = await Future.wait([
          getRadarReportsUseCase.call(),
          checkOngoingMissionUseCase.call(),
        ]);
        final reports = results[0] as List<AnimalReportModel>;
        final ongoing = results[1] as AnimalReportModel?;

        final updatedStartMap = Map<String, LatLng>.from(state.missionStartLocations);
        if (ongoing != null &&
            ongoing.rescuerStartLat != null &&
            ongoing.rescuerStartLng != null) {
          updatedStartMap[ongoing.id] =
              LatLng(ongoing.rescuerStartLat!, ongoing.rescuerStartLng!);
        }

        emit(state.copyWith(
          reports: reports,
          ongoingMission: ongoing,
          clearOngoingMission: ongoing == null,
          actionStatus: RescueActionStatus.idle,
          missionStartLocations: updatedStartMap,
          clearActionMessage: true,
        ));
      } catch (e) {
        emit(state.copyWith(
          actionStatus: RescueActionStatus.error,
          actionNonce: state.actionNonce + 1,
          actionMessage: 'Lỗi tải Radar: ${_cleanError(e)}',
        ));
      }
    });

    on<AcceptMission>((event, emit) async {
      emit(state.copyWith(
        actionStatus: RescueActionStatus.accepting,
        lastActionReportId: event.reportId,
        clearActionMessage: true,
      ));
      try {
        final success = await acceptMissionUseCase.call(
          event.reportId,
          startLat: event.startLat,
          startLng: event.startLng,
        );
        if (success) {
          final updatedStartMap = Map<String, LatLng>.from(state.missionStartLocations);
          if (event.startLat != null && event.startLng != null) {
            updatedStartMap[event.reportId] = LatLng(event.startLat!, event.startLng!);
          }
          // Loại bỏ ca vừa nhận ra khỏi danh sách OPEN trên Radar ngay lập tức
          final remainingReports =
              state.reports.where((r) => r.id != event.reportId).toList();
          emit(state.copyWith(
            reports: remainingReports,
            actionStatus: RescueActionStatus.accepted,
            actionNonce: state.actionNonce + 1,
            lastActionReportId: event.reportId,
            actionMessage: 'Đã nhận ca cứu hộ! Đã lưu tọa độ xuất phát và mở khóa GPS thật.',
            missionStartLocations: updatedStartMap,
          ));
        } else {
          emit(state.copyWith(
            actionStatus: RescueActionStatus.error,
            actionNonce: state.actionNonce + 1,
            lastActionReportId: event.reportId,
            actionMessage: 'Ca cứu hộ này đã có người khác nhận hoặc không tồn tại.',
          ));
        }
      } catch (e) {
        emit(state.copyWith(
          actionStatus: RescueActionStatus.error,
          actionNonce: state.actionNonce + 1,
          lastActionReportId: event.reportId,
          actionMessage: _cleanError(e),
        ));
      }
    });

    on<CompleteMission>((event, emit) async {
      emit(state.copyWith(
        actionStatus: RescueActionStatus.completing,
        lastActionReportId: event.reportId,
        clearActionMessage: true,
      ));
      try {
        final success = await completeMissionUseCase.call(
          event.reportId,
          event.imageFile,
          event.resultStatus,
          event.note,
          rescuerLat: event.rescuerLat,
          rescuerLng: event.rescuerLng,
        );
        if (success) {
          final updatedStartMap = Map<String, LatLng>.from(state.missionStartLocations);
          updatedStartMap.remove(event.reportId);
          emit(state.copyWith(
            clearOngoingMission: true,
            actionStatus: RescueActionStatus.completed,
            actionNonce: state.actionNonce + 1,
            lastActionReportId: event.reportId,
            actionMessage: 'Đã hoàn tất báo cáo kết quả cứu hộ!',
            missionStartLocations: updatedStartMap,
          ));
        } else {
          emit(state.copyWith(
            actionStatus: RescueActionStatus.error,
            actionNonce: state.actionNonce + 1,
            lastActionReportId: event.reportId,
            actionMessage: 'Không thể hoàn tất nhiệm vụ, vui lòng thử lại!',
          ));
        }
      } catch (e) {
        emit(state.copyWith(
          actionStatus: RescueActionStatus.error,
          actionNonce: state.actionNonce + 1,
          lastActionReportId: event.reportId,
          actionMessage: _cleanError(e),
        ));
      }
    });

    on<CancelMissionEvent>((event, emit) async {
      emit(state.copyWith(
        actionStatus: RescueActionStatus.canceling,
        lastActionReportId: event.reportId,
        clearActionMessage: true,
        clearLastCancelResult: true,
      ));
      try {
        final cachedStart = state.missionStartLocations[event.reportId];
        final result = await cancelMissionUseCase.call(
          reportId: event.reportId,
          cancelLat: event.cancelLat,
          cancelLng: event.cancelLng,
          fallbackStartLat: event.fallbackStartLat ?? cachedStart?.latitude,
          fallbackStartLng: event.fallbackStartLng ?? cachedStart?.longitude,
          reason: event.reason,
        );
        if (result.success) {
          final updatedStartMap = Map<String, LatLng>.from(state.missionStartLocations);
          updatedStartMap.remove(event.reportId);
          emit(state.copyWith(
            clearOngoingMission: true,
            actionStatus: RescueActionStatus.canceled,
            actionNonce: state.actionNonce + 1,
            lastActionReportId: event.reportId,
            lastCancelResult: result,
            actionMessage: result.message,
            missionStartLocations: updatedStartMap,
          ));
        } else {
          emit(state.copyWith(
            actionStatus: RescueActionStatus.error,
            actionNonce: state.actionNonce + 1,
            lastActionReportId: event.reportId,
            actionMessage: 'Không thể hủy ca lúc này, vui lòng thử lại!',
          ));
        }
      } catch (e) {
        emit(state.copyWith(
          actionStatus: RescueActionStatus.error,
          actionNonce: state.actionNonce + 1,
          lastActionReportId: event.reportId,
          actionMessage: _cleanError(e),
        ));
      }
    });

    on<ClearRescueActionFeedback>((event, emit) {
      emit(state.copyWith(
        actionStatus: RescueActionStatus.idle,
        clearActionMessage: true,
      ));
    });
  }

  String _cleanError(Object e) {
    return e.toString().replaceAll('Exception: ', '').trim();
  }
}
