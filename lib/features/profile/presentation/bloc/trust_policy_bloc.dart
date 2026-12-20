import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/profile/data/models/trust_policy_config_model.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_trust_policy_config_usecase.dart';

abstract class TrustPolicyEvent extends Equatable {
  const TrustPolicyEvent();

  @override
  List<Object?> get props => [];
}

class LoadTrustPolicyConfig extends TrustPolicyEvent {
  const LoadTrustPolicyConfig();
}

class TrustPolicyState extends Equatable {
  final TrustPolicyConfigModel config;
  final bool isLoading;

  const TrustPolicyState({
    this.config = const TrustPolicyConfigModel(),
    this.isLoading = false,
  });

  TrustPolicyState copyWith({
    TrustPolicyConfigModel? config,
    bool? isLoading,
  }) {
    return TrustPolicyState(
      config: config ?? this.config,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  @override
  List<Object?> get props => [config, isLoading];
}

class TrustPolicyBloc extends Bloc<TrustPolicyEvent, TrustPolicyState> {
  final GetTrustPolicyConfigUseCase getTrustPolicyConfigUseCase;

  TrustPolicyBloc({required this.getTrustPolicyConfigUseCase})
      : super(const TrustPolicyState()) {
    on<LoadTrustPolicyConfig>(_onLoad);
  }

  Future<void> _onLoad(
    LoadTrustPolicyConfig event,
    Emitter<TrustPolicyState> emit,
  ) async {
    emit(state.copyWith(isLoading: true));
    final config = await getTrustPolicyConfigUseCase();
    emit(state.copyWith(config: config, isLoading: false));
  }
}
