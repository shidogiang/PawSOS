import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';

abstract class RescueRepository {
  Future<List<AnimalReportModel>> getRadarReports();
  Future<bool> acceptMission(String reportId, {double? startLat, double? startLng});
  Future<AnimalReportModel?> getOngoingMission();
  Future<bool> completeMission(
    String reportId,
    dynamic photoFile,
    String resultStatus,
    String note, {
    double? rescuerLat,
    double? rescuerLng,
  });
  Future<CancelMissionResult> cancelMission({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  });
}
