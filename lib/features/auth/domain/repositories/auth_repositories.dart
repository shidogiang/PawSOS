import '../entities/user_entity.dart';

abstract class IAuthRepository {
  Future<UserEntity> login(String phone, String password);
  Future<UserEntity> register({
    required String fullName,
    required String phone,
    required String password,
  });
  Future<UserEntity> adminLogin(String identifier, String password);
  Future<UserEntity> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  });
  Future<void> logout();
  Future<UserEntity?> getCurrentUser();
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<String> sendPasswordReset(String identifier);
}
