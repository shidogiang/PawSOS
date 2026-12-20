import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';

class UpdateProfileInfoUseCase {
  final ProfileRepository repository;

  const UpdateProfileInfoUseCase(this.repository);

  Future<void> call({required String fullName, String? email}) =>
      repository.updateProfileInfo(fullName: fullName, email: email);
}
