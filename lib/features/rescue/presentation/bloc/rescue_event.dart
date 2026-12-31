import 'package:equatable/equatable.dart';

abstract class RescueEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class LoadRadarReports extends RescueEvent {}

class AcceptMission extends RescueEvent {
  final String reportId;
  final double? startLat;
  final double? startLng;

  AcceptMission(
    this.reportId, {
    this.startLat,
    this.startLng,
  });

  @override
  List<Object?> get props => [reportId, startLat, startLng];
}

class CompleteMission extends RescueEvent {
  final String reportId;
  final dynamic imageFile;
  final String resultStatus;
  final String note;
  final double? rescuerLat;
  final double? rescuerLng;

  CompleteMission(
    this.reportId,
    this.imageFile,
    this.resultStatus,
    this.note, {
    this.rescuerLat,
    this.rescuerLng,
  });

  @override
  List<Object?> get props => [
        reportId,
        imageFile,
        resultStatus,
        note,
        rescuerLat,
        rescuerLng,
      ];
}

class CancelMissionEvent extends RescueEvent {
  final String reportId;
  final double? cancelLat;
  final double? cancelLng;
  final double? fallbackStartLat;
  final double? fallbackStartLng;
  final String? reason;

  CancelMissionEvent(
    this.reportId, {
    this.cancelLat,
    this.cancelLng,
    this.fallbackStartLat,
    this.fallbackStartLng,
    this.reason,
  });

  @override
  List<Object?> get props => [
        reportId,
        cancelLat,
        cancelLng,
        fallbackStartLat,
        fallbackStartLng,
        reason,
      ];
}

class ClearRescueActionFeedback extends RescueEvent {}
