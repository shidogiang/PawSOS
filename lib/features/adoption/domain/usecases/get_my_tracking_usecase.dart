import 'package:paw_sos/features/adoption/data/datasources/adoption_remote_datasource.dart';
import '../repositories/adoption_repository.dart';

class GetMyTrackingsUseCase {
  final AdoptionRepository repository;
  GetMyTrackingsUseCase(this.repository);

  Future<AdoptionSyncResult> call() async {
    return await repository.getMyTrackings();
  }
}
