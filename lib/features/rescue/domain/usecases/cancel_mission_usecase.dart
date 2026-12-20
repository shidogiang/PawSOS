import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';
import 'package:paw_sos/features/rescue/domain/repositories/rescue_repository.dart';

class CancelMissionUseCase {
  final RescueRepository repository;

  CancelMissionUseCase(this.repository);

  Future<CancelMissionResult> call({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  }) async {
    if (reportId.isEmpty) throw Exception("Lỗi ID nhiệm vụ!");
    return await repository.cancelMission(
      reportId: reportId,
      cancelLat: cancelLat,
      cancelLng: cancelLng,
      fallbackStartLat: fallbackStartLat,
      fallbackStartLng: fallbackStartLng,
      reason: reason,
    );
  }
}
