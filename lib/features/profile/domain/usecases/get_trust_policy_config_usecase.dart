import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';

class GetTrustPolicyConfigUseCase {
  final ProfileRepository repository;

  const GetTrustPolicyConfigUseCase(this.repository);

  Future<TrustPolicyConfigModel> call() => repository.getTrustPolicyConfig();
}
