import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import '../../domain/repositories/rescue_repository.dart';
import '../datasources/rescue_remote_data_source.dart';

class RescueRepositoryImpl implements RescueRepository {
  final RescueRemoteDataSource remoteDataSource;

  RescueRepositoryImpl(this.remoteDataSource);

  @override
  Future<List<AnimalReportModel>> getRadarReports() async {
    return await remoteDataSource.getRadarReports();
  }

  @override
  Future<bool> acceptMission(
    String reportId, {
    double? startLat,
    double? startLng,
  }) async {
    return await remoteDataSource.acceptMission(
      reportId,
      startLat: startLat,
      startLng: startLng,
    );
  }

  @override
  Future<AnimalReportModel?> getOngoingMission() async {
    return await remoteDataSource.getOngoingMission();
  }

  @override
  Future<bool> completeMission(
    String reportId,
    dynamic photoFile,
    String resultStatus,
    String note, {
    double? rescuerLat,
    double? rescuerLng,
  }) async {
    return await remoteDataSource.completeMission(
      reportId: reportId,
      imageFile: photoFile,
      resultStatus: resultStatus,
      note: note,
      rescuerLat: rescuerLat,
      rescuerLng: rescuerLng,
    );
  }

  @override
  Future<CancelMissionResult> cancelMission({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  }) async {
    return await remoteDataSource.cancelMission(
      reportId: reportId,
      cancelLat: cancelLat,
      cancelLng: cancelLng,
      fallbackStartLat: fallbackStartLat,
      fallbackStartLng: fallbackStartLng,
      reason: reason,
    );
  }
}
