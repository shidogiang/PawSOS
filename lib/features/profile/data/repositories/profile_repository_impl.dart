import 'dart:io';
import 'package:paw_sos/features/profile/data/datasources/profile_remote_datasource.dart';
import 'package:paw_sos/features/profile/data/models/profile_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/domain/repositories/profile_repository.dart';

class ProfileRepositoryImpl implements ProfileRepository {
  final ProfileRemoteDataSource remoteDataSource;

  ProfileRepositoryImpl(this.remoteDataSource);

  @override
  Future<ProfileModel> getProfileData() => remoteDataSource.getProfileData();

  @override
  Future<String> uploadAvatar(File imageFile) => remoteDataSource.uploadAvatar(imageFile);

  @override
  Future<void> updateProfileInfo({required String fullName, String? email}) =>
      remoteDataSource.updateProfileInfo(fullName: fullName, email: email);

  @override
  Future<List<TrustHistoryModel>> getTrustScoreHistory() =>
      remoteDataSource.getTrustScoreHistory();

  @override
  Future<TrustPolicyConfigModel> getTrustPolicyConfig() =>
      remoteDataSource.getTrustPolicyConfig();
}
