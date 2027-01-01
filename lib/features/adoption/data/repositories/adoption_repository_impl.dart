import '../../domain/repositories/adoption_repository.dart';
import '../datasources/adoption_remote_datasource.dart';

class AdoptionRepositoryImpl implements AdoptionRepository {
  final AdoptionRemoteDataSource remoteDataSource;

  AdoptionRepositoryImpl(this.remoteDataSource);

  @override
  Future<AdoptionSyncResult> getMyTrackings() async {
    return await remoteDataSource.getMyTrackingsWithSync();
  }

  @override
  Future<AdoptionSubmitResult> submitWeeklyImage(
    String trackingId,
    int week,
    dynamic imageFile,
  ) async {
    return await remoteDataSource.submitWeeklyImage(
      trackingId: trackingId,
      week: week,
      imageFile: imageFile,
    );
  }

  @override
  Future<Map<String, int>> getActivityStats() async {
    return await remoteDataSource.getActivityStats();
  }
}
