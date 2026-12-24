import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/domain/repositories/vet_clinic_repository.dart';

abstract class VetClinicEvent extends Equatable {
  const VetClinicEvent();
  @override
  List<Object?> get props => [];
}

class LoadVetClinicsEvent extends VetClinicEvent {
  final bool forceRefresh;
  const LoadVetClinicsEvent({this.forceRefresh = false});

  @override
  List<Object?> get props => [forceRefresh];
}

class ToggleSaveVetClinicEvent extends VetClinicEvent {
  final VetClinicModel clinic;
  const ToggleSaveVetClinicEvent(this.clinic);

  @override
  List<Object?> get props => [clinic];
}

class AddCustomVetClinicEvent extends VetClinicEvent {
  final VetClinicModel clinic;
  const AddCustomVetClinicEvent(this.clinic);

  @override
  List<Object?> get props => [clinic];
}

class RemoveSavedVetClinicEvent extends VetClinicEvent {
  final String clinicId;
  const RemoveSavedVetClinicEvent(this.clinicId);

  @override
  List<Object?> get props => [clinicId];
}

class ToggleOpenOnlyFilterEvent extends VetClinicEvent {
  const ToggleOpenOnlyFilterEvent();
}

class VetClinicState extends Equatable {
  final List<VetClinicModel> nearbyClinics;
  final List<VetClinicModel> savedClinics;
  final double? userLat;
  final double? userLng;
  final bool isUsingFallbackLocation;
  final bool isLoading;
  final bool onlyOpenNow;
  final String? errorMessage;

  const VetClinicState({
    this.nearbyClinics = const [],
    this.savedClinics = const [],
    this.userLat,
    this.userLng,
    this.isUsingFallbackLocation = false,
    this.isLoading = false,
    this.onlyOpenNow = false,
    this.errorMessage,
  });

  bool isSaved(String clinicId) => savedClinics.any((c) => c.id == clinicId);

  List<VetClinicModel> get filteredNearby {
    if (!onlyOpenNow) return nearbyClinics;
    return nearbyClinics.where((c) => c.isOpenNow == true).toList();
  }

  VetClinicState copyWith({
    List<VetClinicModel>? nearbyClinics,
    List<VetClinicModel>? savedClinics,
    double? userLat,
    double? userLng,
    bool? isUsingFallbackLocation,
    bool? isLoading,
    bool? onlyOpenNow,
    String? errorMessage,
    bool clearError = false,
  }) {
    return VetClinicState(
      nearbyClinics: nearbyClinics ?? this.nearbyClinics,
      savedClinics: savedClinics ?? this.savedClinics,
      userLat: userLat ?? this.userLat,
      userLng: userLng ?? this.userLng,
      isUsingFallbackLocation:
          isUsingFallbackLocation ?? this.isUsingFallbackLocation,
      isLoading: isLoading ?? this.isLoading,
      onlyOpenNow: onlyOpenNow ?? this.onlyOpenNow,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        nearbyClinics,
        savedClinics,
        userLat,
        userLng,
        isUsingFallbackLocation,
        isLoading,
        onlyOpenNow,
        errorMessage,
      ];
}

class VetClinicBloc extends Bloc<VetClinicEvent, VetClinicState> {
  final VetClinicRepository repository;

  VetClinicBloc({required this.repository}) : super(const VetClinicState()) {
    on<LoadVetClinicsEvent>(_onLoad);
    on<ToggleSaveVetClinicEvent>(_onToggleSave);
    on<AddCustomVetClinicEvent>(_onAddCustom);
    on<RemoveSavedVetClinicEvent>(_onRemoveSaved);
    on<ToggleOpenOnlyFilterEvent>((event, emit) {
      emit(state.copyWith(onlyOpenNow: !state.onlyOpenNow));
    });
  }

  Future<void> _onLoad(
    LoadVetClinicsEvent event,
    Emitter<VetClinicState> emit,
  ) async {
    emit(state.copyWith(isLoading: true, clearError: true));
    final saved = await repository.getSavedClinics();
    emit(state.copyWith(savedClinics: saved));

    final locRes = await LocationService.instance.getCurrentLocation(
      highAccuracy: false,
      forceRefresh: event.forceRefresh,
    );

    final hasRealGps = locRes.isSuccess && locRes.position != null;
    final lat = locRes.position?.latitude ?? 10.762622;
    final lng = locRes.position?.longitude ?? 106.660172;
    emit(state.copyWith(
      userLat: lat,
      userLng: lng,
      isUsingFallbackLocation: !hasRealGps,
    ));

    try {
      final nearby = await repository.searchNearbyVets(lat: lat, lng: lng);
      emit(state.copyWith(nearbyClinics: nearby, isLoading: false, clearError: true));
    } catch (e) {
      emit(state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      ));
    }
  }

  Future<void> _onToggleSave(
    ToggleSaveVetClinicEvent event,
    Emitter<VetClinicState> emit,
  ) async {
    if (state.isSaved(event.clinic.id)) {
      await repository.removeSavedClinic(event.clinic.id);
    } else {
      await repository.saveClinic(event.clinic);
    }
    final saved = await repository.getSavedClinics();
    emit(state.copyWith(savedClinics: saved));
  }

  Future<void> _onAddCustom(
    AddCustomVetClinicEvent event,
    Emitter<VetClinicState> emit,
  ) async {
    await repository.saveClinic(event.clinic);
    final saved = await repository.getSavedClinics();
    emit(state.copyWith(savedClinics: saved));
  }

  Future<void> _onRemoveSaved(
    RemoveSavedVetClinicEvent event,
    Emitter<VetClinicState> emit,
  ) async {
    await repository.removeSavedClinic(event.clinicId);
    final saved = await repository.getSavedClinics();
    emit(state.copyWith(savedClinics: saved));
  }
}
