import '../repositories/rescue_repository.dart';

class AcceptMissionUseCase {
  final RescueRepository repository;

  AcceptMissionUseCase(this.repository);

  Future<bool> call(
    String reportId, {
    double? startLat,
    double? startLng,
  }) async {
    if (reportId.isEmpty) return false;
    return await repository.acceptMission(
      reportId,
      startLat: startLat,
      startLng: startLng,
    );
  }
}
