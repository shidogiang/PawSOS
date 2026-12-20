import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';

class GetTrustHistoryUseCase {
  final ProfileRepository repository;

  GetTrustHistoryUseCase(this.repository);

  Future<List<TrustHistoryModel>> call() => repository.getTrustScoreHistory();
}
