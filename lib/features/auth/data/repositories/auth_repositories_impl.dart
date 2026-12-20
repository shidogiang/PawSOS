import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repositories.dart';
import '../datasources/auth_remote_data_source.dart';

class AuthRepositoryImpl implements IAuthRepository {
  final AuthRemoteDataSource remoteDataSource;

  AuthRepositoryImpl(this.remoteDataSource);

  @override
  Future<UserEntity> register({
    required String fullName,
    required String phone,
    required String password,
  }) async {
    return await remoteDataSource.register(fullName, phone, password);
  }

  @override
  Future<UserEntity> login(String phone, String password) async {
    return await remoteDataSource.login(phone, password);
  }

  @override
  Future<UserEntity> adminLogin(String identifier, String password) async {
    return await remoteDataSource.adminLogin(identifier, password);
  }

  @override
  Future<UserEntity> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  }) async {
    return await remoteDataSource.adminRegister(
      fullName: fullName,
      identifier: identifier,
      password: password,
      inviteCode: inviteCode,
    );
  }

  @override
  Future<void> logout() async {
    await remoteDataSource.logout();
  }

  @override
  Future<UserEntity?> getCurrentUser() async {
    return await remoteDataSource.getCurrentUser();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await remoteDataSource.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  @override
  Future<String> sendPasswordReset(String identifier) async {
    return await remoteDataSource.sendPasswordReset(identifier);
  }
}
