import 'dart:io';
import 'package:paw_sos/features/profile/data/models/profile_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';

abstract class ProfileRepository {
  Future<ProfileModel> getProfileData();
  Future<String> uploadAvatar(File imageFile);
  Future<void> updateProfileInfo({required String fullName, String? email});
  Future<List<TrustHistoryModel>> getTrustScoreHistory();
  Future<TrustPolicyConfigModel> getTrustPolicyConfig();
}
