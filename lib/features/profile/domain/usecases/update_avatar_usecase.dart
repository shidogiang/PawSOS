import 'dart:io';
import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';

class UpdateAvatarUseCase {
  final ProfileRepository repository;

  UpdateAvatarUseCase(this.repository);

  Future<String> call(File imageFile) => repository.uploadAvatar(imageFile);
}
