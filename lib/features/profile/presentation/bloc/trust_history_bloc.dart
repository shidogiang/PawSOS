import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/profile/data/models/trust_history_model.dart';
import 'package:paw_sos/features/profile/domain/usecases/get_trust_history_usecase.dart';

enum TrustHistoryFilter { all, bonus, deduction, autoSystem, admin }

abstract class TrustHistoryEvent extends Equatable {
  const TrustHistoryEvent();
  @override
  List<Object?> get props => [];
}

class LoadTrustHistory extends TrustHistoryEvent {
  const LoadTrustHistory();
}

class ChangeTrustHistoryFilter extends TrustHistoryEvent {
  final TrustHistoryFilter filter;
  const ChangeTrustHistoryFilter(this.filter);
  @override
  List<Object?> get props => [filter];
}

class TrustHistoryState extends Equatable {
  final bool isLoading;
  final List<TrustHistoryModel> items;
  final TrustHistoryFilter filter;
  final String? errorMessage;

  const TrustHistoryState({
    this.isLoading = false,
    this.items = const [],
    this.filter = TrustHistoryFilter.all,
    this.errorMessage,
  });

  List<TrustHistoryModel> get filteredItems {
    switch (filter) {
      case TrustHistoryFilter.bonus:
        return items.where((i) => i.pointsDelta > 0).toList();
      case TrustHistoryFilter.deduction:
        return items.where((i) => i.pointsDelta < 0).toList();
      case TrustHistoryFilter.autoSystem:
        return items.where((i) => i.isAutoSystem).toList();
      case TrustHistoryFilter.admin:
        return items.where((i) => !i.isAutoSystem).toList();
      case TrustHistoryFilter.all:
        return items;
    }
  }

  int get totalBonus => items
      .where((i) => i.pointsDelta > 0)
      .fold(0, (sum, i) => sum + i.pointsDelta);

  int get totalDeduction => items
      .where((i) => i.pointsDelta < 0)
      .fold(0, (sum, i) => sum + i.pointsDelta.abs());

  TrustHistoryState copyWith({
    bool? isLoading,
    List<TrustHistoryModel>? items,
    TrustHistoryFilter? filter,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TrustHistoryState(
      isLoading: isLoading ?? this.isLoading,
      items: items ?? this.items,
      filter: filter ?? this.filter,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [isLoading, items, filter, errorMessage];
}

class TrustHistoryBloc extends Bloc<TrustHistoryEvent, TrustHistoryState> {
  final GetTrustHistoryUseCase getTrustHistoryUseCase;

  TrustHistoryBloc({required this.getTrustHistoryUseCase})
      : super(const TrustHistoryState()) {
    on<LoadTrustHistory>((event, emit) async {
      emit(state.copyWith(isLoading: true, clearError: true));
      try {
        final history = await getTrustHistoryUseCase.call();
        emit(state.copyWith(isLoading: false, items: history, clearError: true));
      } catch (e) {
        emit(state.copyWith(
          isLoading: false,
          errorMessage: e.toString().replaceAll('Exception: ', ''),
        ));
      }
    });

    on<ChangeTrustHistoryFilter>((event, emit) {
      emit(state.copyWith(filter: event.filter));
    });
  }
}
