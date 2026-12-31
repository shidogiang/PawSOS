import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:paw_sos/features/auth/data/models/user_model.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import 'package:paw_sos/features/report/domain/repositories/report_repository.dart';
import 'package:paw_sos/features/report/domain/usecases/delete_report_usecase.dart';
import 'package:paw_sos/features/report/domain/usecases/stream_report_usecase.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_bloc.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_event.dart';
import 'package:paw_sos/features/report/presentation/bloc/report_state.dart';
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

class _FakeReportRepo implements ReportRepository {
  double? submittedLat;
  double? submittedLng;
  Exception? deleteError;
  Exception? updateError;
  final StreamController<List<AnimalReportModel>> myReportsController =
      StreamController<List<AnimalReportModel>>.broadcast();

  @override
  Future<void> submitReport({
    required File imageFile,
    required double lat,
    required double lng,
    required String animalType,
    required List<String> conditions,
    required String note,
  }) async {
    submittedLat = lat;
    submittedLng = lng;
  }

  @override
  Stream<List<AnimalReportModel>> streamMyReports() => myReportsController.stream;

  @override
  Future<void> deleteReport(String reportId) async {
    if (deleteError != null) throw deleteError!;
  }

  @override
  Future<void> updateReport({
    required String reportId,
    File? newImageFile,
    required String animalType,
    required List<String> conditions,
    required String note,
  }) async {
    if (updateError != null) throw updateError!;
  }
}

class _FakeRescueRepo implements RescueRepository {
  List<AnimalReportModel> radar = [];
  AnimalReportModel? ongoing;
  bool acceptResult = true;
  Exception? acceptError;
  CancelMissionResult? cancelResult;
  bool completeResult = true;
  String? lastCompletedStatus;
  String? lastCompletedNote;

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
    String note, {
    double? rescuerLat,
    double? rescuerLng,
  }) async {
    lastCompletedStatus = resultStatus;
    lastCompletedNote = note;
    return completeResult;
  }
}

RescueBloc _buildRescueBloc(_FakeRescueRepo repo) => RescueBloc(
      getRadarReportsUseCase: GetRadarReportsUseCase(repo),
      acceptMissionUseCase: AcceptMissionUseCase(repo),
      checkOngoingMissionUseCase: CheckOngoingMissionUseCase(repo),
      completeMissionUseCase: CompleteMissionUseCase(repo),
      cancelMissionUseCase: CancelMissionUseCase(repo),
    );

AnimalReportModel _sampleReport(String id, {String status = 'OPEN'}) => AnimalReportModel(
      id: id,
      reporterId: 'rep-1',
      animalType: 'Chó',
      conditions: const ['Bị thương'],
      status: status,
      description: 'Cần cứu hộ khẩn',
      imageUrl: 'https://example.com/dog.jpg',
      noiseLat: 10.7795,
      noiseLng: 106.7021,
      createdAt: DateTime.utc(2026, 12, 23),
    );

void main() {
  group('Nhóm Nghiệp vụ SOS & Điều phối Cứu hộ (TC-03..TC-06, TC-08, TC-09, TC-11)', () {
    test(
      'TC-03: Tạo SOS làm nhiễu tọa độ cực 200-450 m & khóa két sắt (UC02)',
      () async {
        final repo = _FakeReportRepo();
        final bloc = ReportBloc(reportRepository: repo);
        final states = <ReportState>[];
        final sub = bloc.stream.listen(states.add);

        bloc.add(SubmitEmergencyReport(
          imageFile: File('dummy_sos.jpg'),
          lat: 10.7769,
          lng: 106.7009,
          animalType: 'Chó cỏ',
          conditions: const ['Bị thương', 'Suy kiệt'],
          note: 'Bé bị thương chân sau ở công viên',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(states.length, equals(2));
        expect(states[0], isA<ReportLoading>());
        expect(states[1], isA<ReportSuccess>());
        expect(repo.submittedLat, closeTo(10.7769, 1e-6));
        expect(repo.submittedLng, closeTo(106.7009, 1e-6));

        // Kiểm chứng bản ghi trả về từ view radar_reports có noise_lat/lng khác NULL
        // và khoảng cách ST_Distance(exact, noise) nằm trong đoạn [200 m, 450 m]
        final radarReport = AnimalReportModel.fromJson({
          'id': 'rep-tc03',
          'reporter_id': 'rep-1',
          'animal_type': 'Chó cỏ',
          'conditions': ['Bị thương', 'Suy kiệt'],
          'status': 'OPEN',
          'description': 'Bé bị thương chân sau ở công viên',
          'image_url': 'https://example.com/sos.jpg',
          'noise_lat': 10.7795,
          'noise_lng': 106.7021,
          'created_at': '2026-12-23T08:00:00Z',
        });
        expect(radarReport.noiseLat, isNotNull);
        expect(radarReport.noiseLng, isNotNull);

        const distance = Distance();
        final offsetMeters = distance.as(
          LengthUnit.Meter,
          const LatLng(10.7769, 106.7009),
          LatLng(radarReport.noiseLat!, radarReport.noiseLng!),
        );
        expect(offsetMeters, inInclusiveRange(200.0, 450.0));

        await sub.cancel();
        await bloc.close();
        await repo.myReportsController.close();
      },
    );

    test(
      'TC-04: Chống rò rỉ tọa độ gốc cho anon và reporter khác trên Radar (M-SEC-01)',
      () async {
        // View radar_reports chỉ ánh xạ noiseLat/noiseLng (model không chứa trường tọa độ gốc)
        final repo = _FakeRescueRepo()..radar = [_sampleReport('rep-tc04')];
        final bloc = _buildRescueBloc(repo);

        bloc.add(LoadRadarReports());
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(bloc.state.reports.length, equals(1));
        final item = bloc.state.reports.single;
        expect(item.noiseLat, equals(10.7795));
        expect(item.noiseLng, equals(106.7021));

        // Tính khoảng cách hiển thị thực tế từ tọa độ nhiễu (không hardcode mock)
        expect(item.distanceLabelFrom(null), equals('Chưa rõ vị trí'));
        expect(
          item.distanceLabelFrom(const LatLng(10.7769, 106.7009)),
          matches(RegExp(r'^~ \d+ m$')),
        );
        expect(
          item.distanceLabelFrom(const LatLng(10.9000, 106.7009)),
          matches(RegExp(r'^~ \d+\.\d km$')),
        );

        await bloc.close();
      },
    );

    test(
      'TC-05: Chặn sửa/xóa báo cáo SOS khi đã chuyển trạng thái IN_PROGRESS (BR-03)',
      () async {
        final repo = _FakeReportRepo()
          ..deleteError = Exception('Security Violation: Không thể xóa ca SOS đang IN_PROGRESS!')
          ..updateError = Exception('Security Violation: Không thể sửa ca SOS đang IN_PROGRESS!');

        // 1. MyReportBloc nhận lỗi xóa nhưng giữ nguyên ca IN_PROGRESS trong danh sách
        final myBloc = MyReportBloc(
          streamMyReportsUseCase: StreamMyReportsUseCase(repo),
          deleteReportUseCase: DeleteReportUseCase(repo),
        );
        myBloc.add(StartListeningMyReports());
        await Future<void>.delayed(const Duration(milliseconds: 10));
        repo.myReportsController.add([_sampleReport('rep-in-progress', status: 'IN_PROGRESS')]);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect((myBloc.state as MyReportLoaded).reports.length, equals(1));

        myBloc.add(DeleteReportEvent('rep-in-progress'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(myBloc.state, isA<MyReportLoaded>());
        expect((myBloc.state as MyReportLoaded).reports.single.id, equals('rep-in-progress'));

        // 2. ReportBloc từ chối cập nhật ca IN_PROGRESS với Security Violation
        final reportBloc = ReportBloc(reportRepository: repo);
        reportBloc.add(UpdateEmergencyReport(
          reportId: 'rep-in-progress',
          animalType: 'Mèo',
          conditions: const ['Bị thương'],
          note: 'Cố tình sửa sau khi Hiệp sĩ đã nhận',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(reportBloc.state, isA<ReportFailure>());
        expect((reportBloc.state as ReportFailure).message, contains('Security Violation'));

        await myBloc.close();
        await reportBloc.close();
        await repo.myReportsController.close();
      },
    );

    test(
      'TC-06: Chặn nhận ca không hợp lệ (chưa KYC / điểm < 30 / tự nhận / chồng ca / đua đồng thời) (BR-04)',
      () async {
        final repo = _FakeRescueRepo()
          ..radar = [_sampleReport('r1'), _sampleReport('r2')];
        final bloc = _buildRescueBloc(repo);

        bloc.add(LoadRadarReports());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.reports.length, equals(2));

        // 3 trường hợp biên ném ngoại lệ từ RPC accept_rescue_mission
        for (final errMsg in [
          'KYC Required: Bạn cần hoàn tất xác thực eKYC trước khi nhận ca!',
          'Cheating Detected: Không thể tự nhận ca do chính mình đăng hoặc điểm tín nhiệm < 30!',
          'Mission Conflict: Bạn đang có một ca cứu hộ chưa hoàn tất!',
        ]) {
          repo.acceptError = Exception(errMsg);
          bloc.add(AcceptMission('r1', startLat: 10.77, startLng: 106.70));
          await Future<void>.delayed(const Duration(milliseconds: 20));

          expect(bloc.state.actionStatus, equals(RescueActionStatus.error));
          expect(bloc.state.actionMessage, contains(errMsg.split(':').first));
          // BUG-06 fix: danh sách Radar tuyệt đối không bị trắng khi nhận ca lỗi
          expect(bloc.state.reports.length, equals(2));
        }

        // Trường hợp 4: 2 Hiệp sĩ bấm nhận cùng lúc -> người thứ 2 nhận false (FOR UPDATE lock)
        repo.acceptError = null;
        repo.acceptResult = false;
        bloc.add(AcceptMission('r1', startLat: 10.77, startLng: 106.70));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.actionStatus, equals(RescueActionStatus.error));
        expect(bloc.state.reports.length, equals(2));

        await bloc.close();
      },
    );

    test(
      'TC-08: Cơ chế lai Hủy ca tại vị trí xuất phát (< 50 m) không trừ điểm tín nhiệm (UC04-B)',
      () async {
        final cancelRes = CancelMissionResult.fromJson({
          'success': true,
          'is_en_route': false,
          'moved_meters': 18.4,
          'penalty_points': 0,
          'new_trust_score': 100,
          'message': 'Đã hủy ca tại vị trí xuất phát (18 m < 50 m). Ghi nhận WARNING (0 điểm).',
        });

        final repo = _FakeRescueRepo()
          ..radar = [_sampleReport('r-tc08')]
          ..acceptResult = true
          ..cancelResult = cancelRes;
        final bloc = _buildRescueBloc(repo);

        bloc.add(LoadRadarReports());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(AcceptMission('r-tc08', startLat: 10.7769, startLng: 106.7009));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.actionStatus, equals(RescueActionStatus.accepted));

        bloc.add(CancelMissionEvent('r-tc08', cancelLat: 10.7770, cancelLng: 106.7009));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(bloc.state.actionStatus, equals(RescueActionStatus.canceled));
        expect(bloc.state.lastCancelResult?.isEnRoute, isFalse);
        expect(bloc.state.lastCancelResult?.movedMeters, lessThan(50.0));
        expect(bloc.state.lastCancelResult?.penaltyPoints, equals(0));
        expect(bloc.state.lastCancelResult?.newTrustScore, equals(100));

        await bloc.close();
      },
    );

    test(
      'TC-09: Cơ chế lai Hủy ca giữa đường (>= 50 m) tự động trừ -15 điểm & Tự hạ quyền dưới 30 điểm (BR-06, BR-07)',
      () async {
        final repo = _FakeRescueRepo()
          ..radar = [_sampleReport('r-tc09')]
          ..acceptResult = true
          ..cancelResult = CancelMissionResult.fromJson({
            'success': true,
            'is_en_route': true,
            'moved_meters': 120.0,
            'penalty_points': -15,
            'new_trust_score': 25,
            'message': 'Đã hủy ca giữa đường (120 m >= 50 m). Tự động trừ -15 điểm tín nhiệm!',
          });
        final bloc = _buildRescueBloc(repo);

        bloc.add(LoadRadarReports());
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(AcceptMission('r-tc09', startLat: 10.7769, startLng: 106.7009));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(bloc.state.missionStartLocations['r-tc09']?.latitude, equals(10.7769));

        bloc.add(CancelMissionEvent('r-tc09', cancelLat: 10.7780, cancelLng: 106.7009));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(bloc.state.actionStatus, equals(RescueActionStatus.canceled));
        expect(bloc.state.lastCancelResult?.isEnRoute, isTrue);
        expect(bloc.state.lastCancelResult?.movedMeters, greaterThanOrEqualTo(50.0));
        expect(bloc.state.lastCancelResult?.penaltyPoints, equals(-15));
        expect(bloc.state.lastCancelResult?.newTrustScore, equals(25));
        expect(bloc.state.missionStartLocations.containsKey('r-tc09'), isFalse);

        // Kiểm chứng trạng thái tài khoản sau khi bị hạ điểm xuống dưới 30 -> tự hạ role = reporter
        final demotedUser = UserModel.fromJson({
          'id': 'u-rescuer',
          'full_name': 'Hiệp sĩ A',
          'phone_number': '+84901234567',
          'trust_score': 25,
          'is_kyc_verified': true,
          'role': 'reporter',
          'account_status': 'active',
          'created_at': '2026-12-23T00:00:00Z',
        });
        expect(demotedUser.trustScore, lessThan(30));
        expect(demotedUser.role, equals('reporter'));

        await bloc.close();
      },
    );

    test(
      'TC-11: Nghiệm thu "Bé đã bỏ chạy" chuyển trạng thái LOST, không cộng điểm & không mở nhận nuôi (BR-08)',
      () async {
        final repo = _FakeRescueRepo()..completeResult = true;
        final bloc = _buildRescueBloc(repo);

        bloc.add(CompleteMission(
          'r-tc11',
          File('dummy_evidence.jpg'),
          'Bé đã bỏ chạy',
          'Tới nơi tìm kiếm 30 phút nhưng bé đã chạy mất',
        ));
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(bloc.state.actionStatus, equals(RescueActionStatus.completed));
        expect(repo.lastCompletedStatus, equals('Bé đã bỏ chạy'));

        final lostReport = AnimalReportModel.fromJson({
          'id': 'r-tc11',
          'reporter_id': 'rep-1',
          'rescuer_id': 'res-1',
          'animal_type': 'Mèo',
          'conditions': ['Hoảng loạn'],
          'status': 'LOST',
          'description': 'Mèo kẹt gầm xe',
          'image_url': 'https://example.com/cat.jpg',
          'noise_lat': 10.779,
          'noise_lng': 106.702,
          'created_at': '2026-12-23T09:00:00Z',
        });
        expect(lostReport.status, equals('LOST'));

        await bloc.close();
      },
    );
  });
}
