import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_profile_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/update_avatar_usecase.dart';
import 'package:paw_sos/features/profile/domain/usecases/update_profile_info_usecase.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_event.dart';
import 'package:paw_sos/features/profile/presentation/bloc/profile_state.dart';

class ProfileBloc extends Bloc<ProfileEvent, ProfileState> {
  final GetProfileUseCase getProfileUseCase;
  final UpdateAvatarUseCase updateAvatarUseCase;
  final UpdateProfileInfoUseCase? updateProfileInfoUseCase;

  ProfileBloc({
    required this.getProfileUseCase,
    required this.updateAvatarUseCase,
    this.updateProfileInfoUseCase,
  }) : super(ProfileLoading()) {
    on<LoadProfileData>((event, emit) async {
      if (state is! ProfileLoaded) {
        emit(ProfileLoading());
      }
      try {
        final profileData = await getProfileUseCase.call();
        emit(ProfileLoaded(
          displayName: profileData.displayName,
          phoneNumber: profileData.phoneNumber,
          avatarUrl: profileData.avatarUrl,
          joinDate: profileData.joinDate,
          trustScore: profileData.trustScore,
          rescuedCount: profileData.rescuedCount,
          reportedCount: profileData.reportedCount,
          adoptedCount: profileData.adoptedCount,
          role: profileData.role,
          kycStatus: profileData.kycStatus,
          isKycVerified: profileData.isKycVerified,
          accountStatus: profileData.accountStatus,
          suspendedUntil: profileData.suspendedUntil,
          latestKycRejectionReason: profileData.latestKycRejectionReason,
        ));
      } catch (e) {
        emit(ProfileError(e.toString().replaceAll('Exception: ', '')));
      }
    });

    on<UpdateAvatarRequested>((event, emit) async {
      final current = state;
      if (current is! ProfileLoaded) return;

      emit(current.copyWith(isUploadingAvatar: true, clearFeedback: true));
      try {
        final newAvatarUrl = await updateAvatarUseCase.call(event.imageFile);
        emit(current.copyWith(
          avatarUrl: newAvatarUrl,
          isUploadingAvatar: false,
          feedbackMessage: 'Đã cập nhật ảnh đại diện thành công.',
          isFeedbackError: false,
        ));
      } catch (e) {
        emit(current.copyWith(
          isUploadingAvatar: false,
          feedbackMessage: 'Lỗi đổi ảnh đại diện: ${e.toString().replaceAll('Exception: ', '')}',
          isFeedbackError: true,
        ));
      }
    });

    on<UpdateProfileInfoRequested>((event, emit) async {
      final current = state;
      final useCase = updateProfileInfoUseCase;
      if (current is! ProfileLoaded || useCase == null) return;

      emit(current.copyWith(clearFeedback: true));
      try {
        await useCase.call(fullName: event.fullName, email: event.email);
        emit(current.copyWith(
          displayName: event.fullName.trim(),
          feedbackMessage: 'Đã cập nhật thông tin cá nhân thành công.',
          isFeedbackError: false,
        ));
      } catch (e) {
        emit(current.copyWith(
          feedbackMessage: e.toString().replaceAll('Exception: ', ''),
          isFeedbackError: true,
        ));
      }
    });

    on<ClearProfileFeedback>((event, emit) {
      final current = state;
      if (current is ProfileLoaded) {
        emit(current.copyWith(clearFeedback: true));
      }
    });
  }
}
