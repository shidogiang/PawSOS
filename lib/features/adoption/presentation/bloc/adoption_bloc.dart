import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paw_sos/features/adoption/data/datasources/adoption_remote_datasource.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_event.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_state.dart';
import 'package:paw_sos/features/adoption/domain/usecases/submit_weekly_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_my_tracking_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_activity_stats_usecase.dart';

class AdoptionBloc extends Bloc<AdoptionEvent, AdoptionState> {
  final GetMyTrackingsUseCase getMyTrackingsUseCase;
  final SubmitWeeklyImageUseCase submitWeeklyImageUseCase;
  final GetActivityStatsUseCase getActivityStatsUseCase;

  AdoptionBloc({
    required this.getMyTrackingsUseCase,
    required this.submitWeeklyImageUseCase,
    required this.getActivityStatsUseCase,
  }) : super(const AdoptionState()) {
    on<LoadMyTrackings>((event, emit) async {
      emit(state.copyWith(
        actionStatus: AdoptionActionStatus.loadingList,
        clearMessage: true,
      ));
      try {
        final results = await Future.wait([
          getMyTrackingsUseCase.call(),
          getActivityStatsUseCase.call(),
        ]);

        final syncResult = results[0] as AdoptionSyncResult;
        final stats = results[1] as Map<String, int>;

        final hasNewPenalty = syncResult.newlyPenalizedWeeks > 0;

        emit(state.copyWith(
          trackings: syncResult.trackings,
          otherRescues: syncResult.otherRescues,
          rescuedCount: stats['rescued'] ?? 0,
          reportedCount: stats['reported'] ?? 0,
          hasLoadedOnce: true,
          serverTimeOffset: syncResult.serverTimeOffset,
          actionStatus: hasNewPenalty
              ? AdoptionActionStatus.overduePenaltyTriggered
              : AdoptionActionStatus.idle,
          actionNonce: hasNewPenalty ? state.actionNonce + 1 : state.actionNonce,
          message: hasNewPenalty
              ? 'Cảnh báo trễ hạn: Hệ thống tự động trừ -${syncResult.totalDeductedPoints} điểm tín nhiệm do bỏ lỡ ${syncResult.newlyPenalizedWeeks} tuần nộp ảnh hậu kiểm!'
              : null,
          clearMessage: !hasNewPenalty,
          clearSubmittingTrackingId: true,
        ));
      } catch (e) {
        emit(state.copyWith(
          actionStatus: AdoptionActionStatus.error,
          actionNonce: state.actionNonce + 1,
          message: 'Lỗi tải tiến độ: ${e.toString().replaceAll('Exception: ', '')}',
          clearSubmittingTrackingId: true,
        ));
      }
    });

    on<SubmitWeeklyPhotoEvent>((event, emit) async {
      // Giữ nguyên danh sách và chỉ báo loading trên đúng thẻ đang nộp ảnh (Lỗi 6)
      emit(state.copyWith(
        actionStatus: AdoptionActionStatus.submittingPhoto,
        submittingTrackingId: event.trackingId,
        clearMessage: true,
      ));
      try {
        final submitRes = await submitWeeklyImageUseCase.call(
          event.trackingId,
          event.weekNumber,
          event.imageFile,
        );

        // Tải lại danh sách mới nhất từ Server ngay trong handler để dữ liệu luôn khớp
        final results = await Future.wait([
          getMyTrackingsUseCase.call(),
          getActivityStatsUseCase.call(),
        ]);
        final syncResult = results[0] as AdoptionSyncResult;
        final stats = results[1] as Map<String, int>;

        emit(state.copyWith(
          trackings: syncResult.trackings,
          otherRescues: syncResult.otherRescues,
          rescuedCount: stats['rescued'] ?? state.rescuedCount,
          reportedCount: stats['reported'] ?? state.reportedCount,
          hasLoadedOnce: true,
          serverTimeOffset: syncResult.serverTimeOffset,
          actionStatus: AdoptionActionStatus.photoSubmitted,
          actionNonce: state.actionNonce + 1,
          message: submitRes.message,
          clearSubmittingTrackingId: true,
        ));
      } catch (e) {
        emit(state.copyWith(
          actionStatus: AdoptionActionStatus.error,
          actionNonce: state.actionNonce + 1,
          message: e.toString().replaceAll('Exception: ', ''),
          clearSubmittingTrackingId: true,
        ));
      }
    });

    on<ClearAdoptionFeedbackEvent>((event, emit) {
      emit(state.copyWith(
        actionStatus: AdoptionActionStatus.idle,
        clearMessage: true,
      ));
    });
  }
}
