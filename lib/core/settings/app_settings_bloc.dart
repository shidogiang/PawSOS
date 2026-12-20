import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'app_settings_repository.dart';

abstract class AppSettingsEvent extends Equatable {
  const AppSettingsEvent();
  @override
  List<Object?> get props => [];
}

class LoadAppSettings extends AppSettingsEvent {
  const LoadAppSettings();
}

class ChangeThemeModeEvent extends AppSettingsEvent {
  final ThemeMode themeMode;
  const ChangeThemeModeEvent(this.themeMode);
  @override
  List<Object?> get props => [themeMode];
}

class ChangeRadarRadiusEvent extends AppSettingsEvent {
  final double radiusKm;
  const ChangeRadarRadiusEvent(this.radiusKm);
  @override
  List<Object?> get props => [radiusKm];
}

class AppSettingsState extends Equatable {
  final ThemeMode themeMode;
  final double radarRadiusKm;
  final bool isLoaded;

  const AppSettingsState({
    this.themeMode = ThemeMode.system,
    this.radarRadiusKm = 5.0,
    this.isLoaded = false,
  });

  String get radarRadiusLabel =>
      radarRadiusKm <= 0 ? 'Không giới hạn' : '${radarRadiusKm.toInt()} km';

  AppSettingsState copyWith({
    ThemeMode? themeMode,
    double? radarRadiusKm,
    bool? isLoaded,
  }) {
    return AppSettingsState(
      themeMode: themeMode ?? this.themeMode,
      radarRadiusKm: radarRadiusKm ?? this.radarRadiusKm,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }

  @override
  List<Object?> get props => [themeMode, radarRadiusKm, isLoaded];
}

class AppSettingsBloc extends Bloc<AppSettingsEvent, AppSettingsState> {
  final AppSettingsRepository repository;

  AppSettingsBloc({required this.repository}) : super(const AppSettingsState()) {
    on<LoadAppSettings>((event, emit) async {
      final saved = await repository.load();
      emit(state.copyWith(
        themeMode: saved.themeMode,
        radarRadiusKm: saved.radarRadiusKm,
        isLoaded: true,
      ));
    });

    on<ChangeThemeModeEvent>((event, emit) async {
      emit(state.copyWith(themeMode: event.themeMode));
      await repository.save(
        AppSettings(themeMode: event.themeMode, radarRadiusKm: state.radarRadiusKm),
      );
    });

    on<ChangeRadarRadiusEvent>((event, emit) async {
      emit(state.copyWith(radarRadiusKm: event.radiusKm));
      await repository.save(
        AppSettings(themeMode: state.themeMode, radarRadiusKm: event.radiusKm),
      );
    });
  }
}
