import 'package:equatable/equatable.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => [];
}

class AuthRegisterSubmitted extends AuthEvent {
  final String fullName;
  final String phone;
  final String password;

  const AuthRegisterSubmitted({
    required this.fullName,
    required this.phone,
    required this.password,
  });

  @override
  List<Object?> get props => [fullName, phone, password];
}

class AuthLoginSubmitted extends AuthEvent {
  final String phone;
  final String password;

  const AuthLoginSubmitted({
    required this.phone,
    required this.password,
  });

  @override
  List<Object?> get props => [phone, password];
}

class AuthAdminLoginSubmitted extends AuthEvent {
  final String identifier;
  final String password;

  const AuthAdminLoginSubmitted({
    required this.identifier,
    required this.password,
  });

  @override
  List<Object?> get props => [identifier, password];
}

class AuthAdminRegisterSubmitted extends AuthEvent {
  final String fullName;
  final String identifier;
  final String password;
  final String inviteCode;

  const AuthAdminRegisterSubmitted({
    required this.fullName,
    required this.identifier,
    required this.password,
    required this.inviteCode,
  });

  @override
  List<Object?> get props => [fullName, identifier, password, inviteCode];
}

class AuthLogoutRequested extends AuthEvent {}

class AuthChangePasswordRequested extends AuthEvent {
  final String currentPassword;
  final String newPassword;

  const AuthChangePasswordRequested({
    required this.currentPassword,
    required this.newPassword,
  });

  @override
  List<Object?> get props => [currentPassword, newPassword];
}

class AuthPasswordResetRequested extends AuthEvent {
  final String identifier;

  const AuthPasswordResetRequested(this.identifier);

  @override
  List<Object?> get props => [identifier];
}
