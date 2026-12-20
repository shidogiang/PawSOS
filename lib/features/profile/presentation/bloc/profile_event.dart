import 'dart:io';
import 'package:equatable/equatable.dart';

abstract class ProfileEvent extends Equatable {
  const ProfileEvent();
  @override
  List<Object?> get props => [];
}

class LoadProfileData extends ProfileEvent {}

class UpdateAvatarRequested extends ProfileEvent {
  final File imageFile;
  const UpdateAvatarRequested(this.imageFile);

  @override
  List<Object?> get props => [imageFile.path];
}

class UpdateProfileInfoRequested extends ProfileEvent {
  final String fullName;
  final String? email;

  const UpdateProfileInfoRequested({required this.fullName, this.email});

  @override
  List<Object?> get props => [fullName, email];
}

class ClearProfileFeedback extends ProfileEvent {}
