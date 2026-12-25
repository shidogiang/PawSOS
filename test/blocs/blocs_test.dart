import 'package:flutter_test/flutter_test.dart';
import 'package:paw_sos/features/adoption/data/datasources/adoption_remote_datasouce.dart';
import 'package:paw_sos/features/adoption/data/models/adoption_tracking_model.dart';
import 'package:paw_sos/features/adoption/domain/repositories/adoption_repository.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_activity_stats_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/get_my_tracking_usecase.dart';
import 'package:paw_sos/features/adoption/domain/usecases/submit_weekly_usecase.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_bloc.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_event.dart';
import 'package:paw_sos/features/adoption/presentation/bloc/adoption_state.dart';
import 'package:paw_sos/features/auth/domain/entities/user_entity.dart';
import 'package:paw_sos/features/auth/domain/repositories/auth_repositories.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_event.dart';
import 'package:paw_sos/features/auth/presentation/bloc/auth_state.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/rescue/data/datasources/rescue_remote_data_source.dart';
import 'package:paw_sos/features/rescue/domain/repositories/rescue_repository.dart';
import 'package:paw_sos/features/rescue/domain/usecases/accept_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/cancel_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/complete_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_ongoing_mission_usecase.dart';
import 'package:paw_sos/features/rescue/domain/usecases/get_radar_reports_usecase.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_bloc.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_event.dart';
import 'package:paw_sos/features/rescue/presentation/bloc/rescue_state.dart';
import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';
import 'package:paw_sos/features/vet_clinic/domain/repositories/vet_clinic_repository.dart';
import 'package:paw_sos/features/vet_clinic/presentation/bloc/vet_clinic_bloc.dart';

class _FakeAuthRepo implements IAuthRepository {
  UserEntity? nextUser;
  Exception? nextError;
  String? lastRegisteredPhone;

  @override
  Future<UserEntity> register({
    required String fullName,
    required String phone,
    required String password,
  }) async {
    lastRegisteredPhone = phone;
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<UserEntity> login(String phone, String password) async {
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<UserEntity> adminLogin(String identifier, String password) async {
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<UserEntity> adminRegister({
    required String fullName,
    required String identifier,
    required String password,
    required String inviteCode,
  }) async {
    if (nextError != null) throw nextError!;
    return nextUser!;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<UserEntity?> getCurrentUser() async => nextUser;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<String> sendPasswordReset(String identifier) async => 'ok';
}

class _FakeRescueRepo implements RescueRepository {
  List<AnimalReportModel> radar = [];
  AnimalReportModel? ongoing;
  bool acceptResult = true;
  Exception? acceptError;
  CancelMissionResult? cancelResult;
  bool completeResult = true;

  @override
  Future<List<AnimalReportModel>> getRadarReports() async => radar;

  @override
  Future<AnimalReportModel?> getOngoingMission() async => ongoing;

  @override
  Future<bool> acceptMission(String reportId, {double? startLat, double? startLng}) async {
    if (acceptError != null) throw acceptError!;
    return acceptResult;
  }

  @override
  Future<CancelMissionResult> cancelMission({
    required String reportId,
    double? cancelLat,
    double? cancelLng,
    double? fallbackStartLat,
    double? fallbackStartLng,
    String? reason,
  }) async {
    return cancelResult!;
  }

  @override
  Future<bool> completeMission(
    String reportId,
    dynamic photoFile,
    String resultStatus,
    String note,
  ) async {
    return completeResult;
  }
}

class _FakeAdoptionRepo implements AdoptionRepository {
  AdoptionSyncResult syncResult = const AdoptionSyncResult(trackings: []);
  AdoptionSubmitResult submitResult = const AdoptionSubmitResult(
    success: true,
    submittedWeek: 1,
    trackingStatus: 'IN_PROGRESS',
    allWeeksCompleted: false,
    message: 'OK',
  );

  @override
  Future<AdoptionSyncResult> getMyTrackings() async => syncResult;

  @override
  Future<AdoptionSubmitResult> submitWeeklyImage(String trackingId, int week, dynamic imageFile) async {
    return submitResult;
  }

  @override
  Future<Map<String, int>> getActivityStats() async => {'rescued': 2, 'reported': 3};
}

class _InMemoryVetRepo implements VetClinicRepository {
  final List<VetClinicModel> _saved = [];
  List<VetClinicModel> nearby = [];

  @override
  Future<List<VetClinicModel>> searchNearbyVets({
    required double lat,
    required double lng,
    double radiusMeters = 8000,
  }) async => nearby;

  @override
  Future<List<VetClinicModel>> getSavedClinics() async => List.unmodifiable(_saved);

  @override
  Future<void> saveClinic(VetClinicModel clinic) async {
    _saved.removeWhere((c) => c.id == clinic.id);
    _saved.insert(0, clinic);
  }

  @override
  Future<void> removeSavedClinic(String clinicId) async {
    _saved.removeWhere((c) => c.id == clinicId);
  }
}

void main() {
  group('AuthBloc (TC-01, TC-15)', () {
    test('TC-01: AuthRegisterSubmitted phát AuthLoading -> AuthSuccess', () async {
      final repo = _FakeAuthRepo()
        ..nextUser = UserEntity(
          id: 'u1',
          fullName: 'Nguyễn Văn An',
          phoneNumber: '+84987654321',
          trustScore: 50,
          isKycVerified: false,
          role: 'reporter',
          createdAt: DateTime.utc(2026, 12, 23),
        );

      final bloc = AuthBloc(authRepository: repo);
      final states = <AuthState>[];
      final sub = bloc.stream.listen(states.add);

      bloc.add(const AuthRegisterSubmitted(
        fullName: 'Nguyễn Văn An',
        phone: '+84987654321',
        password: '123456',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(states.length, equals(2));
      expect(states[0], isA<AuthLoading>());
      expect(states[1], isA<AuthSuccess>());
      expect((states[1] as AuthSuccess).user.role, equals('reporter'));
      expect((states[1] as AuthSuccess).user.trustScore, equals(50));

      await sub.cancel();
      await bloc.close();
    });

    test('TC-15: AuthAdminLoginSubmitted phát AuthFailure 403 Forbidden cho tài khoản reporter', () async {
      final repo = _FakeAuthRepo()
        ..nextError = Exception(
          'Truy cập bị từ chối (403 Forbidden): Tài khoản "An" có vai trò "reporter", không có quyền Quản trị viên!',
        );

      final bloc = AuthBloc(authRepository: repo);
      final states = <AuthState>[];
      final sub = bloc.stream.listen(states.add);

      bloc.add(const AuthAdminLoginSubmitted(identifier: '0987654321', password: '123456'));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(states.last, isA<AuthFailure>());
      expect((states.last as AuthFailure).message, contains('403 Forbidden'));

      await sub.cancel();
      await bloc.close();
    });
  });

  group('RescueBloc (TC-06, TC-08, TC-09, TC-11, TC-12, BUG-06)', () {
    AnimalReportModel sampleReport(String id) => AnimalReportModel(
          id: id,
          reporterId: 'rep-1',
          animalType: 'Chó',
          conditions: const ['Bị thương'],
          status: 'OPEN',
          description: 'Cần cứu hộ khẩn',
          imageUrl: 'https://example.com/a.jpg',
          noiseLat: 10.779,
          noiseLng: 106.702,
          createdAt: DateTime.utc(2026, 12, 23),
        );

    test('TC-06 & BUG-06: AcceptMission lỗi KYC Required vẫn giữ nguyên danh sách Radar (không bị trắng)', () async {
      final repo = _FakeRescueRepo()
        ..radar = [sampleReport('r1'), sampleReport('r2')]
        ..acceptError = Exception('KYC Required: Bạn cần hoàn tất xác thực KYC...');

      final bloc = RescueBloc(
        getRadarReportsUseCase: GetRadarReportsUseCase(repo),
        acceptMissionUseCase: AcceptMissionUseCase(repo),
        checkOngoingMissionUseCase: CheckOngoingMissionUseCase(repo),
        completeMissionUseCase: CompleteMissionUseCase(repo),
        cancelMissionUseCase: CancelMissionUseCase(repo),
      );

      bloc.add(LoadRadarReports());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.reports.length, equals(2));

      bloc.add(AcceptMission('r1', startLat: 10.77, startLng: 106.70));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.actionStatus, equals(RescueActionStatus.error));
      expect(bloc.state.actionMessage, contains('KYC Required'));
      // BUG-06 fix: danh sách Radar vẫn còn nguyên 2 ca
      expect(bloc.state.reports.length, equals(2));

      await bloc.close();
    });

    test('TC-06 / TC-09: AcceptMission thành công lưu tọa độ xuất phát, CancelMissionEvent cập nhật phạt', () async {
      final repo = _FakeRescueRepo()
        ..radar = [sampleReport('r1')]
        ..acceptResult = true
        ..cancelResult = const CancelMissionResult(
          success: true,
          isEnRoute: true,
          movedMeters: 120.0,
          penaltyPoints: -15,
          newTrustScore: 85,
          message: 'Đã hủy ca giữa đường (di chuyển 120 m). Hệ thống tự động trừ 15 điểm tín nhiệm!',
        );

      final bloc = RescueBloc(
        getRadarReportsUseCase: GetRadarReportsUseCase(repo),
        acceptMissionUseCase: AcceptMissionUseCase(repo),
        checkOngoingMissionUseCase: CheckOngoingMissionUseCase(repo),
        completeMissionUseCase: CompleteMissionUseCase(repo),
        cancelMissionUseCase: CancelMissionUseCase(repo),
      );

      bloc.add(LoadRadarReports());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      bloc.add(AcceptMission('r1', startLat: 10.7769, startLng: 106.7009));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.actionStatus, equals(RescueActionStatus.accepted));
      expect(bloc.state.reports, isEmpty);
      expect(bloc.state.missionStartLocations['r1']?.latitude, equals(10.7769));

      bloc.add(CancelMissionEvent('r1', cancelLat: 10.7780, cancelLng: 106.7009));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.actionStatus, equals(RescueActionStatus.canceled));
      expect(bloc.state.lastCancelResult?.isEnRoute, isTrue);
      expect(bloc.state.lastCancelResult?.penaltyPoints, equals(-15));
      expect(bloc.state.missionStartLocations.containsKey('r1'), isFalse);

      await bloc.close();
    });
  });

  group('AdoptionBloc (TC-13, TC-14)', () {
    test('TC-14: LoadMyTrackings kích hoạt overduePenaltyTriggered khi server báo trễ hạn', () async {
      final repo = _FakeAdoptionRepo()
        ..syncResult = AdoptionSyncResult(
          trackings: [
            AdoptionTrackingModel(
              id: 't1',
              reportId: 'r1',
              adopterId: 'u1',
              trackingStatus: 'OVERDUE',
              createdAt: DateTime.now().toUtc().subtract(const Duration(minutes: 3)),
              isOverdue: true,
              overduePenaltyCount: 1,
              missedWeeks: const [1],
            ),
          ],
          newlyPenalizedWeeks: 1,
          totalDeductedPoints: 10,
        );

      final bloc = AdoptionBloc(
        getMyTrackingsUseCase: GetMyTrackingsUseCase(repo),
        submitWeeklyImageUseCase: SubmitWeeklyImageUseCase(repo),
        getActivityStatsUseCase: GetActivityStatsUseCase(repo),
      );

      bloc.add(LoadMyTrackings());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.actionStatus, equals(AdoptionActionStatus.overduePenaltyTriggered));
      expect(bloc.state.message, contains('-10 điểm'));
      expect(bloc.state.trackings.first.missedWeeks, equals([1]));

      await bloc.close();
    });
  });

  group('VetClinicBloc (TC-22)', () {
    test('lưu / xóa phòng khám ngoại tuyến và bật lọc chỉ hiện đang mở cửa', () async {
      final repo = _InMemoryVetRepo();
      final bloc = VetClinicBloc(repository: repo);

      const clinic1 = VetClinicModel(
        id: 'osm_node_1',
        name: 'Thú y Sài Gòn 24/7',
        openingHours: '24/7',
        isOpenNow: true,
        distanceKm: 1.2,
      );

      bloc.add(const ToggleSaveVetClinicEvent(clinic1));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.isSaved('osm_node_1'), isTrue);
      expect(bloc.state.savedClinics.length, equals(1));

      bloc.add(const ToggleOpenOnlyFilterEvent());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.onlyOpenNow, isTrue);

      bloc.add(const RemoveSavedVetClinicEvent('osm_node_1'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.isSaved('osm_node_1'), isFalse);

      await bloc.close();
    });
  });
}
